/**
 * @file lfs_job.cpp
 * @brief Implementation of the background scans (see lfs_job.hpp).
 * @license GPL v2.0 License
 */

#include "lfs_job.hpp"

#include <Utils/strings.hpp>

#include <map>


namespace lfs {
	namespace {

		constexpr const char *JOB_METATABLE = "rainjit.lfs.job";
		constexpr const wchar_t *WINDOW_CLASS = L"RainJIT_LfsNotifyWindow";
		constexpr UINT WM_LFS_JOB = WM_APP + 8;


		struct ThreadArgs {
			std::shared_ptr<Job> job;
			HMODULE module;
		};


		/// Main thread only.
		std::map<WPARAM, std::shared_ptr<Job>> g_jobs;
		WPARAM g_nextId = 0;
		HWND g_window = nullptr;



		void logError( Measure *measure, const char *message ) {
			const std::wstring text = L"[RainJIT:LFS] callback: " + utf8_to_wstring( message ? message : "unknown error" );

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
			lua_State *L = job->L;
			const int top = lua_gettop( L );
			bool last = false;
			bool more = false;

			lua_rawgeti( L, LUA_REGISTRYINDEX, job->callback );
			const int count = job->push( L, last, more );

			// Forget the job first: the callback may start another one.
			if ( last ) {
				luaL_unref( L, LUA_REGISTRYINDEX, job->callback );
				g_jobs.erase( id );
			}

			if ( count > 0 && lua_pcall( L, count, 0, 0 ) != LUA_OK )
				logError( job->measure, lua_tostring( L, -1 ) );

			lua_settop( L, top );

			// A timer, unlike a posted message, lets input and painting through
			// between two calls. The callback may have cancelled the job.
			if ( more && g_window && g_jobs.count( id ) )
				SetTimer( g_window, id, USER_TIMER_MINIMUM, nullptr );
		}


		LRESULT CALLBACK notifyProc( HWND window, UINT message, WPARAM wParam, LPARAM lParam ) {
			if ( message == WM_TIMER )
				KillTimer( window, wParam );

			if ( message == WM_LFS_JOB || message == WM_TIMER ) {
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


		DWORD WINAPI jobThread( void *param ) {
			HMODULE module = nullptr;

			// Every C++ object must be destroyed before the thread leaves the DLL.
			{
				const std::unique_ptr<ThreadArgs> args( static_cast<ThreadArgs *>( param ) );
				module = args->module;

				try {
					args->job->run();
				} catch ( const std::exception & ) {
					OutputDebugStringW( L"[RainJIT:LFS] scan: out of memory\n" );
				}
			}

			FreeLibraryAndExitThread( module, 0 );
		}


		int jobCancel( lua_State *L ) {
			const WPARAM id = *static_cast<WPARAM *>( luaL_checkudata( L, 1, JOB_METATABLE ) );
			const auto found = g_jobs.find( id );

			if ( found != g_jobs.end() ) {
				found->second->cancel.store( true );
				luaL_unref( found->second->L, LUA_REGISTRYINDEX, found->second->callback );
				g_jobs.erase( found );

				if ( g_window )
					KillTimer( g_window, id );
			}

			return 0;
		}


		int jobRunning( lua_State *L ) {
			const WPARAM id = *static_cast<WPARAM *>( luaL_checkudata( L, 1, JOB_METATABLE ) );
			lua_pushboolean( L, g_jobs.count( id ) != 0 );
			return 1;
		}

	} // namespace



	void Job::notify() const {
		if ( !cancel.load() )
			PostMessageW( window, WM_LFS_JOB, id, 0 );
	}



	void RegisterJobType( lua_State *L ) {
		if ( luaL_newmetatable( L, JOB_METATABLE ) ) {
			lua_newtable( L );
			lua_pushcfunction( L, jobCancel );
			lua_setfield( L, -2, "cancel" );
			lua_pushcfunction( L, jobRunning );
			lua_setfield( L, -2, "running" );
			lua_setfield( L, -2, "__index" );
		}

		lua_pop( L, 1 );
	}



	int StartJob( lua_State *L, const std::shared_ptr<Job> &job, Measure *measure, int callback ) {
		auto *id = static_cast<WPARAM *>( lua_newuserdata( L, sizeof( WPARAM ) ) );
		*id = ++g_nextId;
		luaL_getmetatable( L, JOB_METATABLE );
		lua_setmetatable( L, -2 );

		if ( !createWindow() ) {
			lua_pushnil( L );
			lua_pushstring( L, "cannot create the notification window" );
			return 2;
		}

		// The callback runs on the main state, even when started from a coroutine.
		job->measure = measure;
		job->L = measure ? measure->L : L;
		job->id = *id;
		job->window = g_window;
		lua_pushvalue( L, callback );
		job->callback = luaL_ref( L, LUA_REGISTRYINDEX );
		g_jobs[job->id] = job;

		auto *args = new ThreadArgs{ job, moduleHandle( 0 ) };
		const HANDLE thread = CreateThread( nullptr, 0, jobThread, args, 0, nullptr );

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



	void Cleanup( Measure *measure ) {
		for ( auto it = g_jobs.begin(); it != g_jobs.end(); ) {
			if ( it->second->measure == measure ) {
				it->second->cancel.store( true );

				if ( g_window )
					KillTimer( g_window, it->first );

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



	std::wstring FullPath( const std::wstring &path ) {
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



	std::wstring LongPath( const std::wstring &full ) {
		if ( full.starts_with( L"\\\\?\\" ) )
			return full;

		if ( full.starts_with( L"\\\\" ) )
			return L"\\\\?\\UNC\\" + full.substr( 2 );

		return L"\\\\?\\" + full;
	}

} // namespace lfs
