/**
 * @file timer.cpp
 * @brief Implementation of the native `timer` module.
 * @license GPL v2.0 License
 *
 * Each Measure has one waitable timer, armed for the nearest deadline of its
 * running timers. A thread pool wait posts a message to a hidden window, so the
 * Lua callbacks always run on Rainmeter's main thread and only one
 * notification is pending at a time. No bang is ever sent from here.
 */

#include "timer.hpp"

#include <RainmeterAPI.hpp>
#include <Utils/strings.hpp>

#include <algorithm>
#include <cmath>
#include <cstring>
#include <memory>
#include <new>
#include <string>
#include <unordered_map>
#include <vector>

#ifndef CREATE_WAITABLE_TIMER_HIGH_RESOLUTION
#define CREATE_WAITABLE_TIMER_HIGH_RESOLUTION 0x00000002
#endif

namespace timer {
	namespace {

		constexpr const char *TIMER_METATABLE = "RainJIT.Timer";
		constexpr const wchar_t *WINDOW_CLASS = L"RainJITTimerNotify";
		constexpr UINT WM_TIMER_DUE = WM_APP + 1;

		constexpr double MIN_INTERVAL = 1.0;
		constexpr double MAX_INTERVAL = 2147483647.0;

		/// A deadline this close is already due.
		constexpr double DUE_TOLERANCE = 0.3;

		/// Shortest wait ever armed, so other messages get a chance to run.
		constexpr double MIN_DELAY = 0.5;

		/// Going backwards, an elapsed time below this has reached the start.
		constexpr double START_TOLERANCE = 0.5;



		enum class State {
			Idle,
			Running,
			Paused,
			Finished
		};



		/// Userdata payload. Must stay trivially destructible.
		struct Timer {
			double interval = MIN_INTERVAL;
			double position = 0.0; ///< Elapsed time at `anchor`.
			double anchor = 0.0; ///< Clock value when `position` was taken.
			double reported = 0.0; ///< Elapsed time of the last callback.
			double due = 0.0; ///< Clock value of the next callback.
			double remaining = 0.0; ///< Time left to `due` when paused.
			double count = 0.0;
			unsigned revision = 0; ///< Changes with every control method.
			unsigned round = 0; ///< Last dispatch that fired this timer.
			int selfRef = LUA_NOREF; ///< Keeps the userdata alive while running.
			int direction = 1;
			State state = State::Idle;
			bool once = false;
			bool deleted = false;
		};



		/// Timers of one Measure. Used on the main thread only.
		struct Scheduler {
			Measure *measure = nullptr;
			HWND window = nullptr;
			HANDLE handle = nullptr;
			PTP_WAIT wait = nullptr;
			bool highResolution = true;
			bool dispatching = false;
			bool closed = false;
			bool warnedInterval = false;
			unsigned round = 0;
			std::vector<Timer *> running; ///< Anchored in the registry, so always valid.
		};



		std::unordered_map<Measure *, std::shared_ptr<Scheduler>> schedulers;
		int windowCount = 0;



		double now() {
			static const double frequency = [] {
				LARGE_INTEGER value;
				QueryPerformanceFrequency( &value );
				return static_cast<double>( value.QuadPart );
			}();

			LARGE_INTEGER counter;
			QueryPerformanceCounter( &counter );
			return static_cast<double>( counter.QuadPart ) * 1000.0 / frequency;
		}



		void logMessage( Measure *measure, int level, const std::wstring &message ) {
			if ( measure && measure->rm )
				RmLog( measure->rm, level, ( L"[RainJIT:Timer] " + message ).c_str() );
		}



		Scheduler *findScheduler( Measure *measure ) {
			auto found = schedulers.find( measure );
			return found != schedulers.end() ? found->second.get() : nullptr;
		}



		VOID CALLBACK onHandleSignaled( PTP_CALLBACK_INSTANCE, PVOID context, PTP_WAIT, TP_WAIT_RESULT ) {
			PostMessageW( static_cast<HWND>( context ), WM_TIMER_DUE, 0, 0 );
		}



		void dispatch( const std::shared_ptr<Scheduler> &scheduler );



		LRESULT CALLBACK windowProc( HWND window, UINT message, WPARAM wParam, LPARAM lParam ) {
			if ( message == WM_TIMER_DUE ) {
				auto *owner = reinterpret_cast<Scheduler *>( GetWindowLongPtrW( window, GWLP_USERDATA ) );

				if ( owner ) {
					auto found = schedulers.find( owner->measure );

					if ( found != schedulers.end() ) {
						// A copy keeps the scheduler alive if a callback unloads the Measure
						const std::shared_ptr<Scheduler> scheduler = found->second;
						dispatch( scheduler );
					}
				}

				return 0;
			}

			return DefWindowProcW( window, message, wParam, lParam );
		}



		/// HINSTANCE of this DLL, not of the host executable.
		HINSTANCE moduleInstance() {
			HMODULE module = nullptr;
			GetModuleHandleExW(
				GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
				reinterpret_cast<LPCWSTR>( &windowProc ),
				&module );
			return module;
		}



		bool createWindow( Scheduler &scheduler ) {
			if ( windowCount == 0 ) {
				WNDCLASSEXW info = { sizeof( WNDCLASSEXW ) };
				info.lpfnWndProc = windowProc;
				info.hInstance = moduleInstance();
				info.lpszClassName = WINDOW_CLASS;

				if ( !RegisterClassExW( &info ) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS )
					return false;
			}

			scheduler.window = CreateWindowExW( 0, WINDOW_CLASS, L"", 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr, moduleInstance(), nullptr );
			if ( !scheduler.window )
				return false;

			SetWindowLongPtrW( scheduler.window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>( &scheduler ) );
			++windowCount;
			return true;
		}



		/// Creates what is still missing: window, waitable timer and thread pool wait.
		bool ensureResources( Scheduler &scheduler ) {
			if ( !scheduler.window && !createWindow( scheduler ) )
				return false;

			if ( !scheduler.handle && scheduler.highResolution ) {
				scheduler.handle = CreateWaitableTimerExW( nullptr, nullptr, CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, TIMER_ALL_ACCESS );

				// Windows older than 10 version 1803
				if ( !scheduler.handle )
					scheduler.highResolution = false;
			}

			if ( !scheduler.handle )
				scheduler.handle = CreateWaitableTimerExW( nullptr, nullptr, 0, TIMER_ALL_ACCESS );

			if ( !scheduler.wait )
				scheduler.wait = CreateThreadpoolWait( onHandleSignaled, scheduler.window, nullptr );

			return scheduler.handle && scheduler.wait;
		}



		void closeHandle( Scheduler &scheduler ) {
			if ( scheduler.wait ) {
				SetThreadpoolWait( scheduler.wait, nullptr, nullptr );
				WaitForThreadpoolWaitCallbacks( scheduler.wait, TRUE );
			}

			if ( scheduler.handle ) {
				CloseHandle( scheduler.handle );
				scheduler.handle = nullptr;
			}
		}



		void destroyResources( Scheduler &scheduler ) {
			closeHandle( scheduler );

			if ( scheduler.wait ) {
				CloseThreadpoolWait( scheduler.wait );
				scheduler.wait = nullptr;
			}

			if ( scheduler.window ) {
				DestroyWindow( scheduler.window );
				scheduler.window = nullptr;

				if ( --windowCount == 0 )
					UnregisterClassW( WINDOW_CLASS, moduleInstance() );
			}
		}



		/// Arms the waitable timer for the nearest deadline.
		void arm( Scheduler &scheduler ) {
			// dispatch() arms once, after the last callback
			if ( scheduler.closed || scheduler.dispatching )
				return;

			if ( scheduler.running.empty() ) {
				if ( scheduler.handle )
					CancelWaitableTimer( scheduler.handle );
				return;
			}

			if ( !ensureResources( scheduler ) ) {
				logMessage( scheduler.measure, LOG_ERROR, L"Failed to create the Windows timer" );
				return;
			}

			double nearest = scheduler.running.front()->due;
			for ( const Timer *item : scheduler.running )
				nearest = std::min( nearest, item->due );

			// Negative means relative, in units of 100 ns
			LARGE_INTEGER delay;
			delay.QuadPart = -static_cast<LONGLONG>( std::max( nearest - now(), MIN_DELAY ) * 10000.0 );

			SetWaitableTimer( scheduler.handle, &delay, 0, nullptr, nullptr, FALSE );
			SetThreadpoolWait( scheduler.wait, scheduler.handle, nullptr );
		}



		double elapsedAt( const Timer &item, double at ) {
			if ( item.state != State::Running )
				return item.position;

			return std::max( item.position + item.direction * ( at - item.anchor ), 0.0 );
		}



		/// Wait until the next callback of a timer that starts at its current position.
		double stepFrom( const Timer &item ) {
			if ( item.direction < 0 )
				return item.once ? item.position : std::min( item.interval, item.position );

			return item.once ? std::max( item.interval - item.position, 0.0 ) : item.interval;
		}



		void rewind( Timer &item ) {
			item.position = 0.0;
			item.reported = 0.0;
			item.remaining = 0.0;
			item.count = 0.0;
			item.direction = 1;
		}



		/// @param index Stack index of the userdata of `item`.
		void attach( lua_State *L, Scheduler &scheduler, Timer &item, int index ) {
			item.state = State::Running;

			if ( item.selfRef == LUA_NOREF ) {
				lua_pushvalue( L, index );
				item.selfRef = luaL_ref( L, LUA_REGISTRYINDEX );
				scheduler.running.push_back( &item );
			}
		}



		void detach( lua_State *L, Scheduler &scheduler, Timer &item, State state ) {
			item.state = state;

			if ( item.selfRef != LUA_NOREF ) {
				std::erase( scheduler.running, &item );
				luaL_unref( L, LUA_REGISTRYINDEX, item.selfRef );
				item.selfRef = LUA_NOREF;
			}
		}



		int traceback( lua_State *L ) {
			const char *message = lua_tostring( L, 1 );
			if ( message )
				luaL_traceback( L, L, message, 1 );
			else
				lua_pushliteral( L, "Lua error without a message" );

			return 1;
		}



		void fire( Scheduler &scheduler, lua_State *L, Timer &item ) {
			const double at = now();
			double elapsed = elapsedAt( item, at );
			bool last = item.once;

			if ( item.direction < 0 ) {
				if ( elapsed <= START_TOLERANCE ) {
					elapsed = 0.0;
					last = true;
				}

				item.count = last ? 0.0 : std::max( item.count - 1.0, 0.0 );
			}

			else
				item.count += 1.0;

			const double dt = elapsed - item.reported;
			item.reported = elapsed;

			const int top = lua_gettop( L );
			lua_pushcfunction( L, traceback );

			// The userdata stays on the stack, alive, until the callback returns
			lua_rawgeti( L, LUA_REGISTRYINDEX, item.selfRef );
			lua_getfenv( L, -1 );
			lua_rawgeti( L, -1, 1 );
			lua_pushnumber( L, dt );
			lua_pushnumber( L, elapsed );
			lua_pushnumber( L, item.count );

			if ( last ) {
				item.position = elapsed;
				detach( L, scheduler, item, State::Finished );
			}

			else {
				item.due += item.interval;

				// Missed ticks are skipped
				if ( item.due <= at )
					item.due += ( std::floor( ( at - item.due ) / item.interval ) + 1.0 ) * item.interval;

				if ( item.direction < 0 )
					item.due = std::min( item.due, at + elapsed );
			}

			const unsigned revision = item.revision;
			const bool failed = lua_pcall( L, 3, 1, top + 1 ) != LUA_OK;

			// The callback unloaded the Measure: nothing here can be touched anymore
			if ( scheduler.closed )
				return;

			if ( failed ) {
				const char *message = lua_tostring( L, -1 );
				logMessage( scheduler.measure, LOG_ERROR, utf8_to_wstring( message ? message : "Lua error" ) );
			}

			const bool stop = failed || ( lua_isboolean( L, -1 ) && !lua_toboolean( L, -1 ) );

			// A control method called by the callback has the last word
			if ( stop && item.revision == revision ) {
				item.position = elapsed;
				detach( L, scheduler, item, State::Finished );
			}

			lua_settop( L, top );
		}



		void dispatch( const std::shared_ptr<Scheduler> &scheduler ) {
			// A callback may open a modal loop, which delivers this message again
			if ( scheduler->dispatching || !scheduler->measure->L )
				return;

			scheduler->dispatching = true;

			lua_State *L = scheduler->measure->L;
			const double at = now();
			const unsigned round = ++scheduler->round;

			// Searched again after each callback, which may change the list
			while ( !scheduler->closed ) {
				Timer *next = nullptr;

				for ( Timer *item : scheduler->running ) {
					if ( item->round != round && item->due <= at + DUE_TOLERANCE ) {
						next = item;
						break;
					}
				}

				if ( !next )
					break;

				next->round = round;
				fire( *scheduler, L, *next );
			}

			scheduler->dispatching = false;
			arm( *scheduler );
		}



		Measure *upvalueMeasure( lua_State *L ) {
			return static_cast<Measure *>( lua_touserdata( L, lua_upvalueindex( 1 ) ) );
		}



		Timer *checkTimer( lua_State *L ) {
			return static_cast<Timer *>( luaL_checkudata( L, 1, TIMER_METATABLE ) );
		}



		/// Every control method returns the timer itself.
		int returnSelf( lua_State *L ) {
			lua_settop( L, 1 );
			return 1;
		}



		int timerPlay( lua_State *L ) {
			Timer &item = *checkTimer( L );
			Scheduler *scheduler = findScheduler( upvalueMeasure( L ) );

			if ( !scheduler || item.deleted || item.state == State::Running )
				return returnSelf( L );

			const double at = now();

			if ( item.state == State::Paused )
				item.due = at + item.remaining;

			else {
				rewind( item );
				item.due = at + item.interval;
			}

			item.anchor = at;
			++item.revision;
			attach( L, *scheduler, item, 1 );
			arm( *scheduler );

			return returnSelf( L );
		}



		int timerPause( lua_State *L ) {
			Timer &item = *checkTimer( L );
			Scheduler *scheduler = findScheduler( upvalueMeasure( L ) );

			if ( !scheduler || item.state != State::Running )
				return returnSelf( L );

			const double at = now();
			item.position = elapsedAt( item, at );
			item.remaining = std::max( item.due - at, 0.0 );
			++item.revision;
			detach( L, *scheduler, item, State::Paused );
			arm( *scheduler );

			return returnSelf( L );
		}



		int timerCancel( lua_State *L ) {
			Timer &item = *checkTimer( L );
			Scheduler *scheduler = findScheduler( upvalueMeasure( L ) );

			if ( !scheduler )
				return returnSelf( L );

			++item.revision;
			detach( L, *scheduler, item, State::Idle );
			rewind( item );
			arm( *scheduler );

			return returnSelf( L );
		}



		int timerRestart( lua_State *L ) {
			Timer &item = *checkTimer( L );
			Scheduler *scheduler = findScheduler( upvalueMeasure( L ) );

			if ( !scheduler || item.deleted )
				return returnSelf( L );

			const double at = now();
			rewind( item );
			item.anchor = at;
			item.due = at + item.interval;
			++item.revision;
			attach( L, *scheduler, item, 1 );
			arm( *scheduler );

			return returnSelf( L );
		}



		int timerReverse( lua_State *L ) {
			Timer &item = *checkTimer( L );
			Scheduler *scheduler = findScheduler( upvalueMeasure( L ) );

			// A timer that never ran has no time to go back through
			if ( !scheduler || item.deleted || item.state == State::Idle )
				return returnSelf( L );

			const double at = now();
			item.position = elapsedAt( item, at );
			item.anchor = at;
			item.direction = -item.direction;
			++item.revision;

			if ( item.direction < 0 && item.position <= 0.0 )
				detach( L, *scheduler, item, State::Finished );

			else {
				item.due = at + stepFrom( item );
				attach( L, *scheduler, item, 1 );
			}

			arm( *scheduler );

			return returnSelf( L );
		}



		int timerDelete( lua_State *L ) {
			timerCancel( L );

			Timer &item = *checkTimer( L );
			item.deleted = true;

			// Drop the callback
			lua_createtable( L, 0, 0 );
			lua_setfenv( L, 1 );

			return returnSelf( L );
		}



		/// Upvalue 1 is the Measure, upvalue 2 the table of methods.
		int timerIndex( lua_State *L ) {
			const Timer &item = *checkTimer( L );

			lua_pushvalue( L, 2 );
			lua_rawget( L, lua_upvalueindex( 2 ) );
			if ( !lua_isnil( L, -1 ) || lua_type( L, 2 ) != LUA_TSTRING )
				return 1;

			const char *key = lua_tostring( L, 2 );

			if ( std::strcmp( key, "playState" ) == 0 ) {
				switch ( item.state ) {
				case State::Running:
					lua_pushliteral( L, "running" );
					break;
				case State::Paused:
					lua_pushliteral( L, "paused" );
					break;
				case State::Finished:
					lua_pushliteral( L, "finished" );
					break;
				default:
					lua_pushliteral( L, "idle" );
					break;
				}
			}

			else if ( std::strcmp( key, "interval" ) == 0 )
				lua_pushnumber( L, item.interval );

			else if ( std::strcmp( key, "count" ) == 0 )
				lua_pushnumber( L, item.count );

			else if ( std::strcmp( key, "elapsed" ) == 0 )
				lua_pushnumber( L, elapsedAt( item, now() ) );

			else
				lua_pushnil( L );

			return 1;
		}



		int timerNewIndex( lua_State *L ) {
			return luaL_error( L, "timer properties are read-only" );
		}



		int createTimer( lua_State *L, bool once ) {
			Measure *measure = upvalueMeasure( L );
			double interval = luaL_checknumber( L, 1 );
			luaL_checktype( L, 2, LUA_TFUNCTION );

			// Also catches NaN
			if ( !( interval >= MIN_INTERVAL ) ) {
				Scheduler *scheduler = findScheduler( measure );

				if ( scheduler && !scheduler->warnedInterval ) {
					scheduler->warnedInterval = true;
					logMessage( measure, LOG_WARNING, L"Interval below 1 ms, using 1 ms" );
				}

				interval = MIN_INTERVAL;
			}

			Timer *item = new ( lua_newuserdata( L, sizeof( Timer ) ) ) Timer();
			item->interval = std::min( interval, MAX_INTERVAL );
			item->once = once;

			luaL_getmetatable( L, TIMER_METATABLE );
			lua_setmetatable( L, -2 );

			// The callback lives in the environment of the userdata, not in the registry
			lua_createtable( L, 1, 0 );
			lua_pushvalue( L, 2 );
			lua_rawseti( L, -2, 1 );
			lua_setfenv( L, -2 );

			return 1;
		}



		int timerEvery( lua_State *L ) {
			return createTimer( L, false );
		}



		int timerAfter( lua_State *L ) {
			return createTimer( L, true );
		}



		int moduleIndex( lua_State *L ) {
			const Scheduler *scheduler = findScheduler( upvalueMeasure( L ) );

			if ( scheduler && lua_type( L, 2 ) == LUA_TSTRING && std::strcmp( lua_tostring( L, 2 ), "precision" ) == 0 )
				lua_pushstring( L, scheduler->highResolution ? "high" : "system" );
			else
				lua_pushnil( L );

			return 1;
		}



		int moduleNewIndex( lua_State *L ) {
			if ( lua_type( L, 2 ) != LUA_TSTRING || std::strcmp( lua_tostring( L, 2 ), "precision" ) != 0 ) {
				lua_rawset( L, 1 );
				return 0;
			}

			const char *value = lua_tostring( L, 3 );
			const bool high = value && std::strcmp( value, "high" ) == 0;

			if ( !high && !( value && std::strcmp( value, "system" ) == 0 ) )
				return luaL_error( L, "timer.precision must be 'high' or 'system'" );

			Scheduler *scheduler = findScheduler( upvalueMeasure( L ) );

			if ( scheduler && scheduler->highResolution != high ) {
				closeHandle( *scheduler );
				scheduler->highResolution = high;
				arm( *scheduler );
			}

			return 0;
		}



		/// Pushes a closure with the Measure of the module as upvalue 1.
		void setFunction( lua_State *L, Measure *measure, const char *name, lua_CFunction function ) {
			lua_pushlightuserdata( L, measure );
			lua_pushcclosure( L, function, 1 );
			lua_setfield( L, -2, name );
		}



		void createMetatable( lua_State *L, Measure *measure ) {
			if ( luaL_newmetatable( L, TIMER_METATABLE ) ) {
				lua_pushlightuserdata( L, measure );

				lua_createtable( L, 0, 6 );
				setFunction( L, measure, "play", timerPlay );
				setFunction( L, measure, "pause", timerPause );
				setFunction( L, measure, "cancel", timerCancel );
				setFunction( L, measure, "restart", timerRestart );
				setFunction( L, measure, "reverse", timerReverse );
				setFunction( L, measure, "delete", timerDelete );

				lua_pushcclosure( L, timerIndex, 2 );
				lua_setfield( L, -2, "__index" );

				lua_pushcfunction( L, timerNewIndex );
				lua_setfield( L, -2, "__newindex" );
			}

			lua_pop( L, 1 );
		}



		int openModule( lua_State *L ) {
			Measure *measure = upvalueMeasure( L );

			auto &scheduler = schedulers[measure];
			if ( !scheduler ) {
				scheduler = std::make_shared<Scheduler>();
				scheduler->measure = measure;
			}

			createMetatable( L, measure );

			lua_createtable( L, 0, 2 );
			setFunction( L, measure, "every", timerEvery );
			setFunction( L, measure, "after", timerAfter );

			lua_createtable( L, 0, 2 );
			setFunction( L, measure, "__index", moduleIndex );
			setFunction( L, measure, "__newindex", moduleNewIndex );
			lua_setmetatable( L, -2 );

			return 1;
		}

	} // namespace



	void RegisterModule( lua_State *L, Measure *measure ) {
		lua_getglobal( L, "package" );
		lua_getfield( L, -1, "preload" );

		lua_pushlightuserdata( L, measure );
		lua_pushcclosure( L, openModule, 1 );
		lua_setfield( L, -2, "timer" );

		lua_pop( L, 2 );
	}



	void Cleanup( Measure *measure ) {
		auto found = schedulers.find( measure );
		if ( found == schedulers.end() )
			return;

		// The registry references die with lua_close()
		Scheduler &scheduler = *found->second;
		scheduler.closed = true;
		scheduler.running.clear();
		destroyResources( scheduler );
		schedulers.erase( found );
	}

} // namespace timer
