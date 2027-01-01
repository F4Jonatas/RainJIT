/**
 * @file lfs_list.cpp
 * @brief Implementation of lfs.list (see lfs_list.hpp).
 * @license GPL v2.0 License
 */

// TODO: list shell: and ::{GUID} folders, only folders on disk are read now

#include "lfs_list.hpp"
#include "lfs_job.hpp"

#include <Utils/strings.hpp>

#include <algorithm>
#include <deque>
#include <iterator>
#include <vector>


namespace lfs {
	namespace {

		constexpr size_t BATCH_ITEMS = 500; ///< Most items of one callback call.
		constexpr ULONGLONG PROGRESS_MS = 200;


		/// What to list. Read only after the scan starts.
		struct Config {
			std::wstring path; ///< Absolute, without a trailing backslash.
			bool subfolders = false;
			bool hidden = false;
		};

		struct Entry {
			std::shared_ptr<const std::wstring> folder; ///< Folder that holds it.
			std::wstring file;
			DWORD attributes = 0;
			unsigned long long size = 0;
			FILETIME created{};
			FILETIME accessed{};
			FILETIME modified{};
		};



		std::wstring join( const std::wstring &folder, const std::wstring &file ) {
			return folder.back() == L'\\' ? folder + file : folder + L'\\' + file;
		}


		HANDLE openFolder( const std::wstring &folder, WIN32_FIND_DATAW &data ) {
			return FindFirstFileExW( join( LongPath( folder ), L"*" ).c_str(), FindExInfoBasic, &data, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH );
		}


		/**
		 * @brief Walk the folders level by level, without recursion.
		 *
		 * Junctions and symbolic links are listed but not entered. `publish`
		 * takes the items found so far, and empties the vector.
		 */
		template <typename Publish>
		void scan( const Config &config, const std::atomic<bool> &cancel, unsigned long long &skipped, Publish publish ) {
			std::deque<std::wstring> pending{ config.path };
			std::vector<Entry> found;
			ULONGLONG last = GetTickCount64();

			auto flush = [&]() {
				if ( found.size() < BATCH_ITEMS && GetTickCount64() - last < PROGRESS_MS )
					return;

				publish( found );
				last = GetTickCount64();
			};

			while ( !pending.empty() && !cancel.load() ) {
				const auto folder = std::make_shared<const std::wstring>( std::move( pending.front() ) );
				pending.pop_front();

				WIN32_FIND_DATAW data;
				const HANDLE handle = openFolder( *folder, data );

				if ( handle == INVALID_HANDLE_VALUE ) {
					if ( GetLastError() != ERROR_FILE_NOT_FOUND )
						skipped += 1;
					continue;
				}

				do {
					if ( wcscmp( data.cFileName, L"." ) == 0 || wcscmp( data.cFileName, L".." ) == 0 )
						continue;

					if ( !config.hidden && ( data.dwFileAttributes & FILE_ATTRIBUTE_HIDDEN ) )
						continue;

					const bool directory = ( data.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY ) != 0;

					Entry entry;
					entry.folder = folder;
					entry.file = data.cFileName;
					entry.attributes = data.dwFileAttributes;
					entry.created = data.ftCreationTime;
					entry.accessed = data.ftLastAccessTime;
					entry.modified = data.ftLastWriteTime;

					if ( !directory )
						entry.size = ( static_cast<unsigned long long>( data.nFileSizeHigh ) << 32 ) | data.nFileSizeLow;

					// Other reparse points (cloud folders, for example) are regular folders.
					const bool link = ( data.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT ) && IsReparseTagNameSurrogate( data.dwReserved0 );

					if ( directory && config.subfolders && !link )
						pending.push_back( join( *folder, entry.file ) );

					found.push_back( std::move( entry ) );
					flush();

				} while ( !cancel.load() && FindNextFileW( handle, &data ) );

				FindClose( handle );
				flush();
			}

			publish( found );
		}



		void pushText( lua_State *L, const char *name, const std::wstring &value ) {
			const std::string text = wstring_to_utf8( value );
			lua_pushlstring( L, text.c_str(), text.size() );
			lua_setfield( L, -2, name );
		}


		void pushFlag( lua_State *L, const char *name, bool value ) {
			lua_pushboolean( L, value );
			lua_setfield( L, -2, name );
		}


		void pushNumber( lua_State *L, const char *name, double value ) {
			lua_pushnumber( L, value );
			lua_setfield( L, -2, name );
		}


		/// Seconds since 1970, as in lfs.attributes.
		void pushTime( lua_State *L, const char *name, const FILETIME &time ) {
			constexpr long long EPOCH = 116444736000000000LL;
			const long long ticks = static_cast<long long>( ( static_cast<unsigned long long>( time.dwHighDateTime ) << 32 ) | time.dwLowDateTime );

			pushNumber( L, name, static_cast<double>( ( ticks - EPOCH ) / 10000000 ) );
		}


		void pushEntry( lua_State *L, const Entry &entry ) {
			const bool directory = ( entry.attributes & FILE_ATTRIBUTE_DIRECTORY ) != 0;
			const size_t dot = entry.file.rfind( L'.' );

			// Folders have no extension, and ".gitignore" is only a name.
			const bool extension = !directory && dot != std::wstring::npos && dot > 0 && dot + 1 < entry.file.size();

			lua_createtable( L, 0, 13 );
			pushText( L, "path", *entry.folder );
			pushText( L, "file", entry.file );
			pushText( L, "filePath", join( *entry.folder, entry.file ) );
			pushText( L, "name", extension ? entry.file.substr( 0, dot ) : entry.file );

			if ( extension )
				pushText( L, "ext", entry.file.substr( dot + 1 ) );

			pushText( L, "type", directory ? L"folder" : L"file" );
			pushNumber( L, "size", static_cast<double>( entry.size ) );
			pushFlag( L, "directory", directory );
			pushFlag( L, "hidden", ( entry.attributes & FILE_ATTRIBUTE_HIDDEN ) != 0 );
			pushFlag( L, "system", ( entry.attributes & FILE_ATTRIBUTE_SYSTEM ) != 0 );
			pushTime( L, "dateCreated", entry.created );
			pushTime( L, "dateLastAccessed", entry.accessed );
			pushTime( L, "dateModified", entry.modified );
		}


		template <typename Iterator>
		void pushEntries( lua_State *L, Iterator first, Iterator end ) {
			lua_createtable( L, static_cast<int>( std::distance( first, end ) ), 0 );

			for ( int index = 1; first != end; ++first, ++index ) {
				pushEntry( L, *first );
				lua_rawseti( L, -2, index );
			}
		}



		/// Background scan: items wait here until the callback takes them.
		struct ListJob : Job {
			Config config;

			// Guarded by the job mutex.
			std::deque<Entry> waiting;
			unsigned long long skipped = 0;
			bool done = false;
			bool posted = false;

			void publish( std::vector<Entry> &found, unsigned long long unreadable, bool last ) {
				bool post = false;

				{
					std::lock_guard<std::mutex> lock( mutex );
					waiting.insert( waiting.end(), std::make_move_iterator( found.begin() ), std::make_move_iterator( found.end() ) );
					skipped = unreadable;
					done = last;

					if ( !posted && ( last || !waiting.empty() ) ) {
						posted = true;
						post = true;
					}
				}

				found.clear();

				if ( post )
					notify();
			}

			void run() override {
				unsigned long long unreadable = 0;

				scan( config, cancel, unreadable, [this, &unreadable]( std::vector<Entry> &found ) { publish( found, unreadable, false ); } );

				std::vector<Entry> none;
				publish( none, unreadable, true );
			}

			int push( lua_State *state, bool &last, bool &more ) override {
				std::vector<Entry> batch;
				unsigned long long unreadable = 0;

				{
					std::lock_guard<std::mutex> lock( mutex );
					const auto end = waiting.begin() + static_cast<std::ptrdiff_t>( ( std::min )( waiting.size(), BATCH_ITEMS ) );
					batch.assign( std::make_move_iterator( waiting.begin() ), std::make_move_iterator( end ) );
					waiting.erase( waiting.begin(), end );

					more = !waiting.empty();
					last = done && !more;
					posted = more;
					unreadable = skipped;
				}

				if ( batch.empty() && !last )
					return 0;

				pushEntries( state, batch.begin(), batch.end() );
				lua_pushboolean( state, last );
				lua_pushnumber( state, static_cast<lua_Number>( unreadable ) );
				return 3;
			}
		};



		/**
		 * @brief lfs.list( path [, options] [, callback] )
		 *
		 * Without callback the folder is read now and the items returned, with the
		 * number of subfolders that could not be opened. With it, the folder is
		 * read on another thread, `callback( items, done, skipped )` receives the
		 * items in batches, and the function returns a job with cancel() and
		 * running().
		 *
		 * Options: `subfolders` and `hidden` (both default false).
		 */
		int list( lua_State *L ) {
			auto *measure = static_cast<Measure *>( lua_touserdata( L, lua_upvalueindex( 1 ) ) );
			const char *path = luaL_checkstring( L, 1 );
			int options = 0;
			int callback = 0;

			if ( lua_isfunction( L, 2 ) )
				callback = 2;
			else {
				if ( !lua_isnoneornil( L, 2 ) ) {
					luaL_checktype( L, 2, LUA_TTABLE );
					options = 2;
				}

				if ( !lua_isnoneornil( L, 3 ) ) {
					luaL_checktype( L, 3, LUA_TFUNCTION );
					callback = 3;
				}
			}

			auto job = std::make_shared<ListJob>();
			Config &config = job->config;

			if ( options ) {
				lua_getfield( L, options, "subfolders" );
				config.subfolders = lua_toboolean( L, -1 ) != 0;
				lua_getfield( L, options, "hidden" );
				config.hidden = lua_toboolean( L, -1 ) != 0;
				lua_pop( L, 2 );
			}

			config.path = FullPath( utf8_to_wstring( path ) );

			// "C:\" keeps its backslash.
			while ( config.path.size() > 3 && config.path.back() == L'\\' )
				config.path.pop_back();

			const DWORD attributes = config.path.empty() ? INVALID_FILE_ATTRIBUTES : GetFileAttributesW( LongPath( config.path ).c_str() );
			const char *problem = nullptr;

			if ( attributes == INVALID_FILE_ATTRIBUTES )
				problem = "path not found";
			else if ( !( attributes & FILE_ATTRIBUTE_DIRECTORY ) )
				problem = "not a folder";
			else {
				WIN32_FIND_DATAW data;
				const HANDLE handle = openFolder( config.path, data );

				if ( handle != INVALID_HANDLE_VALUE )
					FindClose( handle );
				else if ( GetLastError() != ERROR_FILE_NOT_FOUND )
					problem = "cannot be opened";
			}

			if ( problem ) {
				lua_pushnil( L );
				lua_pushfstring( L, "cannot list '%s': %s", path, problem );
				return 2;
			}

			if ( !callback ) {
				std::vector<Entry> items;
				unsigned long long skipped = 0;

				scan( config, job->cancel, skipped, [&items]( std::vector<Entry> &found ) {
					items.insert( items.end(), std::make_move_iterator( found.begin() ), std::make_move_iterator( found.end() ) );
					found.clear();
				} );

				pushEntries( L, items.begin(), items.end() );
				lua_pushnumber( L, static_cast<lua_Number>( skipped ) );
				return 2;
			}

			return StartJob( L, job, measure, callback );
		}

	} // namespace



	void RegisterList( lua_State *L, Measure *measure ) {
		lua_pushlightuserdata( L, measure );
		lua_pushcclosure( L, list, 1 );
		lua_setfield( L, -2, "list" );
	}

} // namespace lfs
