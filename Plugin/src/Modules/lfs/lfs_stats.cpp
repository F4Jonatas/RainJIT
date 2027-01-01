/**
 * @file lfs_stats.cpp
 * @brief Implementation of lfs.stats (see lfs_stats.hpp).
 * @license GPL v2.0 License
 */

#include "lfs_stats.hpp"
#include "lfs_job.hpp"

#include <Utils/strings.hpp>

#include <unordered_map>
#include <vector>


namespace lfs {
	namespace {

		constexpr ULONGLONG PROGRESS_MS = 200;


		/// What to scan. Read only after the scan starts.
		struct Config {
			std::wstring root;                                   ///< Long path form.
			std::wstring path;                                   ///< Path shown to Lua.
			std::vector<std::string> groups;                     ///< Group names, "unknown" included.
			std::unordered_map<std::wstring, size_t> extensions; ///< Lowercase, no dot.
			size_t unknown = 0;
			bool hidden = false;
		};

		struct Count {
			unsigned long long size = 0;
			unsigned long long files = 0;
		};

		struct Totals {
			unsigned long long size = 0;
			unsigned long long files = 0;
			unsigned long long folders = 0;
			unsigned long long skipped = 0; ///< Folders that could not be opened.
			std::vector<Count> groups;
		};



		void addFile( const Config &config, const WIN32_FIND_DATAW &data, Totals &totals ) {
			const unsigned long long size = ( static_cast<unsigned long long>( data.nFileSizeHigh ) << 32 ) | data.nFileSizeLow;
			size_t group = config.unknown;

			if ( const wchar_t *dot = wcsrchr( data.cFileName, L'.' ) ) {
				std::wstring extension = dot + 1;
				CharLowerBuffW( extension.data(), static_cast<DWORD>( extension.size() ) );

				const auto found = config.extensions.find( extension );
				if ( found != config.extensions.end() )
					group = found->second;
			}

			totals.size += size;
			totals.files += 1;
			totals.groups[group].size += size;
			totals.groups[group].files += 1;
		}


		/**
		 * @brief Walk the tree without recursion.
		 *
		 * Junctions and symbolic links are not followed. `progress` is called
		 * every PROGRESS_MS.
		 */
		template <typename Progress>
		void scan( const Config &config, Totals &totals, const std::atomic<bool> &cancel, Progress progress ) {
			std::vector<std::wstring> pending{ config.root };
			ULONGLONG last = GetTickCount64();

			totals.groups.assign( config.groups.size(), Count{} );

			while ( !pending.empty() && !cancel.load() ) {
				std::wstring directory = std::move( pending.back() );
				pending.pop_back();

				if ( directory.back() != L'\\' )
					directory += L'\\';

				WIN32_FIND_DATAW data;
				const HANDLE handle = FindFirstFileExW( ( directory + L'*' ).c_str(), FindExInfoBasic, &data, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH );

				if ( handle == INVALID_HANDLE_VALUE ) {
					if ( GetLastError() != ERROR_FILE_NOT_FOUND )
						totals.skipped += 1;
					continue;
				}

				do {
					if ( !config.hidden && ( data.dwFileAttributes & FILE_ATTRIBUTE_HIDDEN ) )
						continue;

					if ( !( data.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY ) ) {
						addFile( config, data, totals );
						continue;
					}

					if ( wcscmp( data.cFileName, L"." ) == 0 || wcscmp( data.cFileName, L".." ) == 0 )
						continue;

					// Other reparse points (cloud folders, for example) are regular folders.
					if ( ( data.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT ) && IsReparseTagNameSurrogate( data.dwReserved0 ) )
						continue;

					totals.folders += 1;
					pending.push_back( directory + data.cFileName );

				} while ( !cancel.load() && FindNextFileW( handle, &data ) );

				FindClose( handle );

				if ( GetTickCount64() - last >= PROGRESS_MS ) {
					last = GetTickCount64();
					progress( totals );
				}
			}
		}



		void pushNumber( lua_State *L, const char *name, unsigned long long value ) {
			lua_pushnumber( L, static_cast<lua_Number>( value ) );
			lua_setfield( L, -2, name );
		}


		void pushResult( lua_State *L, const Config &config, const Totals &totals, bool done ) {
			const std::string path = wstring_to_utf8( config.path );

			lua_newtable( L );
			lua_pushlstring( L, path.c_str(), path.size() );
			lua_setfield( L, -2, "path" );
			pushNumber( L, "size", totals.size );
			pushNumber( L, "files", totals.files );
			pushNumber( L, "folders", totals.folders );
			pushNumber( L, "skipped", totals.skipped );
			lua_pushboolean( L, done );
			lua_setfield( L, -2, "done" );

			lua_newtable( L );

			for ( size_t i = 0; i < totals.groups.size() && i < config.groups.size(); ++i ) {
				if ( totals.groups[i].files == 0 )
					continue;

				lua_newtable( L );
				pushNumber( L, "size", totals.groups[i].size );
				pushNumber( L, "files", totals.groups[i].files );
				lua_setfield( L, -2, config.groups[i].c_str() );
			}

			lua_setfield( L, -2, "groups" );
		}



		/// Background scan: only the latest totals are kept for the callback.
		struct StatsJob : Job {
			Config config;

			// Guarded by the job mutex.
			Totals snapshot;
			bool done = false;
			bool posted = false;

			void publish( const Totals &totals, bool last ) {
				bool post = false;

				{
					std::lock_guard<std::mutex> lock( mutex );
					snapshot = totals;
					done = last;
					post = last || !posted;
					posted = true;
				}

				if ( post )
					notify();
			}

			void run() override {
				Totals totals;
				scan( config, totals, cancel, [this]( const Totals &current ) { publish( current, false ); } );
				publish( totals, true );
			}

			int push( lua_State *state, bool &last, bool & ) override {
				Totals totals;

				{
					std::lock_guard<std::mutex> lock( mutex );
					totals = snapshot;
					last = done;
					posted = false;
				}

				pushResult( state, config, totals, last );
				return 1;
			}
		};



		/// Lowercase extension without the dot.
		std::wstring extensionKey( const char *text ) {
			std::wstring extension = utf8_to_wstring( *text == '.' ? text + 1 : text );
			CharLowerBuffW( extension.data(), static_cast<DWORD>( extension.size() ) );
			return extension;
		}


		/**
		 * @brief Read `{ name = { ['.ext'] = true } }` or `{ name = { 'ext' } }`.
		 *
		 * Entries of other types are ignored; nothing here raises a Lua error.
		 */
		void readGroups( lua_State *L, int index, Config &config ) {
			lua_pushnil( L );

			while ( lua_next( L, index ) ) {
				if ( lua_type( L, -2 ) == LUA_TSTRING && lua_istable( L, -1 ) ) {
					const size_t group = config.groups.size();
					config.groups.emplace_back( lua_tostring( L, -2 ) );
					const int list = lua_gettop( L );
					lua_pushnil( L );

					while ( lua_next( L, list ) ) {
						if ( lua_type( L, -2 ) == LUA_TSTRING && lua_toboolean( L, -1 ) )
							config.extensions[extensionKey( lua_tostring( L, -2 ) )] = group;
						else if ( lua_type( L, -1 ) == LUA_TSTRING )
							config.extensions[extensionKey( lua_tostring( L, -1 ) )] = group;

						lua_pop( L, 1 );
					}
				}

				lua_pop( L, 1 );
			}
		}


		/**
		 * @brief lfs.stats( path [, options] [, callback] )
		 *
		 * Without callback the folder is scanned now and the result returned.
		 * With it, the scan runs on another thread, the callback receives partial
		 * results (`done = false`) and then the final one, and the function
		 * returns a job with cancel() and running().
		 *
		 * Options: `groups` (name to extensions) and `hidden` (default false).
		 */
		int stats( lua_State *L ) {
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

			auto job = std::make_shared<StatsJob>();
			Config &config = job->config;

			if ( options ) {
				lua_getfield( L, options, "hidden" );
				config.hidden = lua_toboolean( L, -1 ) != 0;
				lua_pop( L, 1 );

				lua_getfield( L, options, "groups" );
				if ( lua_istable( L, -1 ) )
					readGroups( L, lua_gettop( L ), config );
				lua_pop( L, 1 );
			}

			for ( config.unknown = 0; config.unknown < config.groups.size(); ++config.unknown ) {
				if ( config.groups[config.unknown] == "unknown" )
					break;
			}

			if ( config.unknown == config.groups.size() )
				config.groups.emplace_back( "unknown" );

			config.path = FullPath( utf8_to_wstring( path ) );
			config.root = LongPath( config.path );

			const DWORD attributes = GetFileAttributesW( config.root.c_str() );

			if ( attributes == INVALID_FILE_ATTRIBUTES || !( attributes & FILE_ATTRIBUTE_DIRECTORY ) ) {
				lua_pushnil( L );
				lua_pushfstring( L, "cannot scan '%s': %s", path, attributes == INVALID_FILE_ATTRIBUTES ? "path not found" : "not a folder" );
				return 2;
			}

			if ( !callback ) {
				Totals totals;
				scan( config, totals, job->cancel, []( const Totals & ) {} );
				pushResult( L, config, totals, true );
				return 1;
			}

			return StartJob( L, job, measure, callback );
		}

	} // namespace



	void RegisterStats( lua_State *L, Measure *measure ) {
		lua_pushlightuserdata( L, measure );
		lua_pushcclosure( L, stats, 1 );
		lua_setfield( L, -2, "stats" );
	}

} // namespace lfs
