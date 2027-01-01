/**
 * @file measure.cpp
 * @brief Implementation of Measure structure methods.
 * @license GPL v2.0 License
 *
 * Contains all logic related to:
 * - Lua lifecycle
 * - Update execution
 * - Deferred initialization
 * - Script arguments (`Params` option → `rain.args`)
 * - Rainmeter interaction
 */

#include <algorithm>
#include <charconv>
#include <string>
#include <system_error>
#include <unordered_map>
#include <vector>

#include <Includes/measure.hpp>
#include <utils/strings.hpp>
#include <utils/util.hpp>




namespace {

	/**
	 * @brief Push a string value converted to the most appropriate Lua type.
	 *
	 * Conversion order (same rules as `rain:var()`):
	 * 1. Boolean (`true`/`false`, case-insensitive)
	 * 2. Integer
	 * 3. Number (floating point)
	 * 4. String
	 *
	 * @param[in,out] L Lua state.
	 * @param[in] value Value in UTF-16.
	 *
	 * @post Exactly one value is pushed onto the Lua stack.
	 */
	void pushTypedValue( lua_State *L, const std::wstring &value ) {
		std::string utf8 = wstring_to_utf8( value );

		/* Boolean */
		if ( _stricmp( utf8.c_str(), "true" ) == 0 ) {
			lua_pushboolean( L, 1 );
			return;
		}
		if ( _stricmp( utf8.c_str(), "false" ) == 0 ) {
			lua_pushboolean( L, 0 );
			return;
		}

		/* Integer */
		long long intVal;
		auto [ ptr, ec ] = std::from_chars( utf8.data(), utf8.data() + utf8.size(), intVal );

		if ( ec == std::errc() && ptr == utf8.data() + utf8.size() ) {
			lua_pushinteger( L, static_cast<lua_Integer>( intVal ) );
			return;
		}

		/* Float */
		double floatVal;
		auto [ ptrf, ecf ] = std::from_chars( utf8.data(), utf8.data() + utf8.size(), floatVal );

		if ( ecf == std::errc() && ptrf == utf8.data() + utf8.size() ) {
			lua_pushnumber( L, floatVal );
			return;
		}

		/* Fallback: string */
		lua_pushlstring( L, utf8.c_str(), utf8.length() );
	}



	/**
	 * @brief Split the raw `Params` string into `key=value` entries.
	 *
	 * Entries are separated by `|`. A literal `|` can be written as `\|`.
	 * Any other backslash is kept untouched, so Windows paths remain valid.
	 *
	 * @param[in] raw Raw `Params` value.
	 * @return List of non-empty entries (untrimmed).
	 */
	std::vector<std::wstring> splitParams( const std::wstring &raw ) {
		std::vector<std::wstring> entries;
		std::wstring current;

		for ( size_t i = 0; i < raw.size(); ++i ) {
			wchar_t c = raw[ i ];

			if ( c == L'\\' && i + 1 < raw.size() && raw[ i + 1 ] == L'|' ) {
				current += L'|';
				++i;
			}

			else if ( c == L'|' ) {
				entries.push_back( current );
				current.clear();
			}

			else
				current += c;
		}

		entries.push_back( current );
		return entries;
	}



	/**
	 * @brief Build and push the `args` table from the raw `Params` string.
	 *
	 * Syntax: `key=value|key2=value2|flag`
	 * - Keys and values are trimmed.
	 * - Values may be wrapped in double quotes to preserve spaces.
	 * - An entry without `=` is a flag and becomes `true`.
	 * - Entries with an empty key are ignored.
	 * - Values are converted to boolean, integer, number or string.
	 * - Duplicate keys: the last one wins.
	 *
	 * @param[in,out] L Lua state.
	 * @param[in] raw Raw `Params` value.
	 *
	 * @post Exactly one table is pushed onto the Lua stack.
	 */
	void pushParams( lua_State *L, const std::wstring &raw ) {
		lua_newtable( L );

		if ( trimW( raw ).empty() )
			return;

		for ( const std::wstring &entry : splitParams( raw ) ) {
			std::wstring item = trimW( entry );
			if ( item.empty() )
				continue;

			size_t eq = item.find( L'=' );

			/* Flag without value → true */
			if ( eq == std::wstring::npos ) {
				std::string key = wstring_to_utf8( item );
				lua_pushlstring( L, key.c_str(), key.length() );
				lua_pushboolean( L, 1 );
				lua_settable( L, -3 );
				continue;
			}

			std::wstring wkey = trimW( item.substr( 0, eq ) );
			std::wstring wvalue = trimW( item.substr( eq + 1 ) );

			if ( wkey.empty() )
				continue;

			/* Quoted value: strip quotes and keep content as string */
			bool quoted = wvalue.size() >= 2 && wvalue.front() == L'"' && wvalue.back() == L'"';

			std::string key = wstring_to_utf8( wkey );
			lua_pushlstring( L, key.c_str(), key.length() );

			if ( quoted ) {
				std::string str = wstring_to_utf8( wvalue.substr( 1, wvalue.size() - 2 ) );
				lua_pushlstring( L, str.c_str(), str.length() );
			}

			else
				pushTypedValue( L, wvalue );

			lua_settable( L, -3 );
		}
	}



	/** Interval between the skin visibility checks that precede the fade countdown. */
	constexpr UINT INIT_POLL_MS = 50;

	/** Maximum number of checks (5 seconds) before the countdown starts anyway. */
	constexpr int INIT_MAX_POLLS = 100;

	/** Measures waiting for rain:init(), indexed by timer id. Main thread only. */
	std::unordered_map<UINT_PTR, Measure *> initTimers;



	/**
	 * @brief Timer procedure of the deferred initialization.
	 *
	 * The timer is one-shot: it is killed here and armed again when another step
	 * is needed. An id that is no longer registered belongs to a cancelled timer.
	 */
	void CALLBACK initTimerProc( HWND, UINT, UINT_PTR id, DWORD ) {
		KillTimer( nullptr, id );

		auto it = initTimers.find( id );
		if ( it == initTimers.end() )
			return;

		Measure *measure = it->second;
		initTimers.erase( it );
		measure->initTimer = 0;

		// Last use of the pointer: rain:init() may run from here
		measure->onInitTimer();
	}

} // namespace




/**
 * @brief Construct a Measure instance with safe defaults.
 */
Measure::Measure() :
	skin( nullptr ),
	rm( nullptr ),
	L( nullptr ),
	hwnd( nullptr ),
	ready( false ),
	initCalled( false ),
	timeInitialized( false ) {}




/**
 * @brief Destroy the Measure instance.
 *
 * Safely releases the Lua state.
 */
Measure::~Measure() {
	cancelInit();

	if ( L ) {
		lua_close( L );
		L = nullptr;
	}
}




/**
 * @brief Increment the update counter and apply safety wrap.
 * @return The new accumulated update count (raw unsigned long long).
 */
unsigned long long Measure::incrementAndGetUpdates() {
	accumulatedUpdates++;

	if ( accumulatedUpdates >= MAX_UPDATES_COUNT )
		accumulatedUpdates = 0;

	return accumulatedUpdates;
}




/**
 * @brief Build the `rain.args` table from the `Params` option.
 *
 * The table is stored in the Lua registry and returned by
 * the `rain.args` property (see measure_lua.cpp).
 */
void Measure::loadArgs() {
	if ( !L || !rm )
		return;

	// Release previous table (if any)
	if ( argsRef != LUA_NOREF ) {
		luaL_unref( L, LUA_REGISTRYINDEX, argsRef );
		argsRef = LUA_NOREF;
	}

	std::wstring raw = RmReadString( rm, L"Params", L"" );

	pushParams( L, raw );
	argsRef = luaL_ref( L, LUA_REGISTRYINDEX ); // pops the table
}




/**
 * @brief Per-frame update dispatcher.
 *
 * Calls Lua `rain:update(au, dt)` if present.
 */
void Measure::onUpdate( double deltaTime ) {
	if ( !ready )
		return;

	lua_getglobal( L, "rain" );

	if ( lua_istable( L, -1 ) ) {
		lua_getfield( L, -1, "update" );

		if ( lua_isfunction( L, -1 ) ) {
			lua_pushvalue( L, -2 );
			lua_pushinteger( L, static_cast<lua_Integer>( accumulatedUpdates ) );
			lua_pushnumber( L, deltaTime );

			if ( lua_pcall( L, 3, 0, 0 ) != LUA_OK ) {
				const char *err = lua_tostring( L, -1 );

				if ( err && *err ) {
					std::wstring werr = L"Error in rain:update(): " + utf8_to_wstring( err );
					RmLog( rm, LOG_WARNING, werr.c_str() );
				}

				lua_pop( L, 1 );
			}
		}

		else
			lua_pop( L, 1 );
	}

	lua_pop( L, 1 );
}




/**
 * @brief One-time Lua initialization.
 *
 * Executes rain:init() exactly once when the skin is ready.
 */
void Measure::onInit() {
	// releaseInit() calls again when the depot is unlocked
	if ( initHolds > 0 )
		return;

	if ( !ready && IsWindow( hwnd ) )
		ready = true;

	if ( !ready || initCalled )
		return;

	initCalled = true;
	initScheduled.store( true, std::memory_order_relaxed );

	lua_getglobal( L, "rain" );

	if ( lua_istable( L, -1 ) ) {
		lua_getfield( L, -1, "init" );

		if ( lua_isfunction( L, -1 ) ) {
			lua_pushvalue( L, -2 );

			if ( lua_pcall( L, 1, 0, 0 ) != LUA_OK ) {
				const char *err = lua_tostring( L, -1 );
				if ( err && *err ) {
					std::wstring werr = L"Error in rain:init(): " + utf8_to_wstring( err );
					RmLog( rm, LOG_WARNING, werr.c_str() );
				}
				lua_pop( L, 1 );
			}
		}
		else
			lua_pop( L, 1 );
	}

	lua_pop( L, 1 );
}




/**
 * @brief Execute a Rainmeter bang safely.
 */
void Measure::bang( const std::wstring &cmd ) {
	if ( !cmd.empty() )
		RmExecute( skin, cmd.c_str() );
}




std::wstring Measure::absPath( const std::wstring &path ) {
	if ( !rm || path.empty() )
		return L"";

	const wchar_t *expanded = RmReplaceVariables( rm, path.c_str() );
	if ( !expanded || !*expanded )
		return L"";

	const wchar_t *raw = RmPathToAbsolute( rm, expanded );
	if ( !raw || !*raw )
		return L"";

	return util::CanonicalizePath( raw );
}




/**
 * @brief Resolve a Rainmeter variable to its final value.
 *
 * Leading/trailing whitespace in the variable name is ignored.
 */
std::wstring Measure::var( const std::wstring &name ) {
	const std::wstring trimmedName = trimW( name );

	if ( !rm || trimmedName.empty() )
		return L"";

	// clang-format off
	std::wstring expr =
		util::IsValidRainmeterVar( trimmedName )
			? L"#" + trimmedName + L"#"
			: trimmedName;
	// clang-format on

	LPCWSTR result = RmReplaceVariables( rm, expr.c_str() );

	if ( !result || expr == result )
		return L"";

	return std::wstring( result );
}




/**
 * @brief Set or persist a Rainmeter variable.
 *
 * Leading/trailing whitespace in name and value is ignored.
 */
void Measure::setVar( const std::wstring &name, const std::wstring &value, const std::wstring &filePath ) {
	const std::wstring trimmedName  = trimW( name );
	const std::wstring trimmedValue = trimW( value );

	if ( !skin || trimmedName.empty() )
		return;

	// clang-format off
	std::wstring cmd =
		filePath.empty()
			? L"!SetVariable \"" + trimmedName + L"\" \"" + trimmedValue + L"\""
			: L"!WriteKeyValue variables \"" + trimmedName + L"\" \"" + trimmedValue + L"\" \"" + filePath + L"\"";
	// clang-format on

	RmExecute( skin, cmd.c_str() );
}




/**
 * @brief Schedule delayed execution of rain:init().
 *
 * Runs entirely on the main thread, driven by a Windows timer.
 */
void Measure::scheduleInit() {
	if ( initScheduled.exchange( true ) )
		return;

	initPolls = 0;
	initFading = false;
	onInitTimer();
}




/**
 * @brief One step of the deferred initialization.
 *
 * Waits until the skin window is visible, then counts down the fade duration
 * and runs rain:init().
 */
void Measure::onInitTimer() {
	if ( initFading ) {
		onInit();
		return;
	}

	const bool visible = IsWindow( hwnd ) && IsWindowVisible( hwnd );

	if ( !visible && initPolls < INIT_MAX_POLLS ) {
		++initPolls;
		armInitTimer( INIT_POLL_MS );
		return;
	}

	initFading = true;
	armInitTimer( static_cast<UINT>( std::max( fadeDurationMs, 0 ) ) );
}




/**
 * @brief Arm the one-shot timer of the deferred initialization.
 */
void Measure::armInitTimer( UINT milliseconds ) {
	initTimer = SetTimer( nullptr, 0, milliseconds, initTimerProc );

	if ( initTimer )
		initTimers[initTimer] = this;

	else
		RmLog( rm, LOG_WARNING, L"[RainJIT] Failed to create the timer of rain:init()" );
}




/**
 * @brief Cancel a pending deferred initialization.
 */
void Measure::cancelInit() {
	if ( !initTimer )
		return;

	KillTimer( nullptr, initTimer );
	initTimers.erase( initTimer );
	initTimer = 0;
}




/**
 * @brief Hold rain:init() back.
 */
void Measure::holdInit() {
	++initHolds;
}




/**
 * @brief Release one hold and schedule rain:init() with the last one.
 */
void Measure::releaseInit() {
	if ( initHolds == 0 || --initHolds > 0 )
		return;

	// A pending timer of the fade-in runs rain:init() by itself
	if ( initCalled || initTimer || !initScheduled.load() )
		return;

	initFading = true;
	armInitTimer( 0 );
}
