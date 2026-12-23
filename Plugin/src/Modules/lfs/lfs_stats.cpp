/**
 * @file lfs_stats.cpp
 * @brief Implementation of lfs.stats (see lfs_stats.hpp).
 * @license GPL v2.0 License
 *
 * The worker thread never touches Lua: it fills a snapshot guarded by a mutex
 * and posts a message to a message-only window, whose procedure runs on the
 * main thread and calls the Lua callback. Jobs are found by id, so a late
 * message for a cancelled job is ignored. Each worker holds a reference to the
 * DLL until it exits.
 */

#include "lfs_stats.hpp"

#include <Utils/strings.hpp>

#include <atomic>
#include <map>
#include <memory>
#include <mutex>
#include <unordered_map>
#include <vector>


namespace lfs {
	namespace {

		constexpr const char *JOB_METATABLE = "rainjit.lfs.job";
		constexpr const wchar_t *WINDOW_CLASS = L"RainJIT_LfsNotifyWindow";
		constexpr UINT WM_LFS_STATS = WM_APP + 8;
		constexpr ULONGLONG PROGRESS_MS = 200;


		/// What to scan. Read only after the scan starts.
		struct Config {
			std::wstring root;                                 ///< Long path form.
			std::wstring path;                                 ///< Path shown to Lua.
			std::vector<std::string> groups;                   ///< Group names, "unknown" included.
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

		struct Job {
			Config config;
			std::atomic<bool> cancel{ false };

			std::mutex mutex; ///< Guards the three members below.
			Totals snapshot;
			bool done = false;
			bool posted = false;

			// Main thread only.
			Measure *measure = nullptr;
			lua_State *L = nullptr;
			int callback = LUA_NOREF;

			HWND window = nullptr;
			WPARAM id = 0;
		};

		/// Main thread only.
		std::map<WPARAM, std::shared_ptr<Job>> g_jobs;
		WPARAM g_nextId = 0;
		HWND g_window = nullptr;



		// ---------------------------------------------------------------------
		// Scan
		// ---------------------------------------------------------------------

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


		struct ThreadArgs {
			std::shared_ptr<Job> job;
			HMODULE module;
		};


		void runJob( Job &job ) {
			Totals totals;

			auto publish = [&job]( const Totals &current, bool done ) {
				bool post = false;

				{
					std::lock_guard<std::mutex> lock( job.mutex );
					job.snapshot = current;
					job.done = done;
					post = done || !job.posted;
					job.posted = true;
				}

				if ( post && !job.cancel.load() )
					PostMessageW( job.window, WM_LFS_STATS, job.id, 0 );
			};

			scan( job.config, totals, job.cancel, [&publish]( const Totals &current ) { publish( current, false ); } );
			publish( totals, true );
		}


		DWORD WINAPI statsThread( void *param ) {
			HMODULE module = nullptr;

			// Every C++ object must be destroyed before the thread leaves the DLL.
			{
				const std::unique_ptr<ThreadArgs> args( static_cast<ThreadArgs *>( param ) );
				module = args->module;

				try {
					runJob( *args->job );
				} catch ( const std::exception & ) {
					OutputDebugStringW( L"[RainJIT:LFS] stats: out of memory\n" );
				}
			}

			FreeLibraryAndExitThread( module, 0 );
		}



		// ---------------------------------------------------------------------
		// Delivery (main thread)
		// ---------------------------------------------------------------------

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


		void logError( Measure *measure, const char *message ) {
			const std::wstring text = L"[RainJIT:LFS] stats: " + utf8_to_wstring( message ? message : "unknown error" );

			if ( measure && measure->rm )
				RmLog( measure->rm, LOG_ERROR, text.c_str() );
			else
				OutputDebugStringW( text.c_str() );
		}


		void deliver( WPARAM id ) {
			const auto found = g_jobs.find( id );

			if ( found == g_jobs.end() )
				return;

			const std::shared_ptr<Job> job = found->second;
			Totals totals;
			bool done = false;

			{
				std::lock_guard<std::mutex> lock( job->mutex );
				totals = job->snapshot;
				done = job->done;
				job->posted = false;
			}

			lua_State *L = job->L;
			const int top = lua_gettop( L );
			lua_rawgeti( L, LUA_REGISTRYINDEX, job->callback );

			// Forget the job first: the callback may start another one.
			if ( done ) {
				luaL_unref( L, LUA_REGISTRYINDEX, job->callback );
				g_jobs.erase( id );
			}

			pushResult( L, job->config, totals, done );

			if ( lua_pcall( L, 1, 0, 0 ) != LUA_OK )
				logError( job->measure, lua_tostring( L, -1 ) );

			lua_settop( L, top );
		}


		LRESULT CALLBACK notifyProc( HWND window, UINT message, WPARAM wParam, LPARAM lParam ) {
			if ( message == WM_LFS_STATS ) {
				deliver( wParam );
				return 0;
			}

			return DefWindowProcW( window, message, wParam, lParam );
		}


		HMODULE moduleHandle( DWORD flags ) {
			HMODULE module = nullptr;
			GetModuleHandleExW( GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | flags, reinterpret_cast<LPCWSTR>( &notifyProc ), &module );
			return module;
		}


		bool createWindow() {
			if ( g_window )
				return true;

			WNDCLASSEXW info = { sizeof( info ) };
			info.lpfnWndProc = notifyProc;
			info.hInstance = moduleHandle( GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT );
			info.lpszClassName = WINDOW_CLASS;

			if ( !RegisterClassExW( &info ) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS )
				return false;

			g_window = CreateWindowExW( 0, WINDOW_CLASS, L"", 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr, info.hInstance, nullptr );
			return g_window != nullptr;
		}



		// ---------------------------------------------------------------------
		// Lua
		// ---------------------------------------------------------------------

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


		/// Absolute path without the long path prefix.
		std::wstring fullPath( const std::wstring &path ) {
			std::wstring input = path;

			// "C:" alone means the current folder of the drive.
			if ( input.size() == 2 && input[1] == L':' )
				input += L'\\';

			const DWORD size = GetFullPathNameW( input.c_str(), 0, nullptr, nullptr );
			if ( size == 0 )
				return input;

			std::wstring full( size, L'\0' );
			full.resize( GetFullPathNameW( input.c_str(), size, full.data(), nullptr ) );
			return full;
		}


		std::wstring longPath( const std::wstring &full ) {
			if ( full.starts_with( L"\\\\?\\" ) )
				return full;

			if ( full.starts_with( L"\\\\" ) )
				return L"\\\\?\\UNC\\" + full.substr( 2 );

			return L"\\\\?\\" + full;
		}


		int jobCancel( lua_State *L ) {
			const WPARAM id = *static_cast<WPARAM *>( luaL_checkudata( L, 1, JOB_METATABLE ) );
			const auto found = g_jobs.find( id );

			if ( found != g_jobs.end() ) {
				found->second->cancel.store( true );
				luaL_unref( found->second->L, LUA_REGISTRYINDEX, found->second->callback );
				g_jobs.erase( found );
			}

			return 0;
		}


		int jobRunning( lua_State *L ) {
			const WPARAM id = *static_cast<WPARAM *>( luaL_checkudata( L, 1, JOB_METATABLE ) );
			lua_pushboolean( L, g_jobs.count( id ) != 0 );
			return 1;
		}


		int startJob( lua_State *L, const std::shared_ptr<Job> &job, int callback ) {
			auto *id = static_cast<WPARAM *>( lua_newuserdata( L, sizeof( WPARAM ) ) );
			*id = ++g_nextId;
			luaL_getmetatable( L, JOB_METATABLE );
			lua_setmetatable( L, -2 );

			if ( !createWindow() ) {
				lua_pushnil( L );
				lua_pushstring( L, "cannot create the notification window" );
				return 2;
			}

			job->id = *id;
			job->window = g_window;
			lua_pushvalue( L, callback );
			job->callback = luaL_ref( L, LUA_REGISTRYINDEX );
			g_jobs[job->id] = job;

			auto *args = new ThreadArgs{ job, moduleHandle( 0 ) };
			const HANDLE thread = CreateThread( nullptr, 0, statsThread, args, 0, nullptr );

			if ( !thread ) {
				FreeLibrary( args->module );
				delete args;
				luaL_unref( L, LUA_REGISTRYINDEX, job->callback );
				g_jobs.erase( job->id );
				lua_pushnil( L );
				lua_pushstring( L, "cannot create the thread" );
				return 2;
			}

			SetThreadPriority( thread, THREAD_PRIORITY_BELOW_NORMAL );
			CloseHandle( thread );
			return 1;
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

			auto job = std::make_shared<Job>();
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

			config.path = fullPath( utf8_to_wstring( path ) );
			config.root = longPath( config.path );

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

			job->measure = measure;
			// The callback runs on the main state, even when started from a coroutine.
			job->L = measure ? measure->L : L;
			return startJob( L, job, callback );
		}

	} // namespace



	void RegisterStats( lua_State *L, Measure *measure ) {
		if ( luaL_newmetatable( L, JOB_METATABLE ) ) {
			lua_newtable( L );
			lua_pushcfunction( L, jobCancel );
			lua_setfield( L, -2, "cancel" );
			lua_pushcfunction( L, jobRunning );
			lua_setfield( L, -2, "running" );
			lua_setfield( L, -2, "__index" );
		}

		lua_pop( L, 1 );

		lua_pushlightuserdata( L, measure );
		lua_pushcclosure( L, stats, 1 );
		lua_setfield( L, -2, "stats" );
	}



	void Cleanup( Measure *measure ) {
		for ( auto it = g_jobs.begin(); it != g_jobs.end(); ) {
			if ( it->second->measure == measure ) {
				it->second->cancel.store( true );
				it = g_jobs.erase( it );
			} else
				++it;
		}

		// The last scan is gone: release the window before the DLL can unload.
		if ( g_jobs.empty() && g_window ) {
			DestroyWindow( g_window );
			g_window = nullptr;
			UnregisterClassW( WINDOW_CLASS, moduleHandle( GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT ) );
		}
	}

} // namespace lfs
