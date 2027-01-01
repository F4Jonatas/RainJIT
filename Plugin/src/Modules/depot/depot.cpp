/**
 * @file depot.cpp
 * @brief Lua bindings of the Depot as a Lua module.
 * @license GPL v2.0 License
 *
 * A depot is created from a table, every field being optional:
 * - `config`   root config, default `#ROOTCONFIG#`
 * - `skin`     skin folder below the root config, default the current one,
 *              `..` is the parent folder
 * - `group`    group of names chosen by the script, default none
 * - `filepath` another file, default `#@#.depot` of the config
 *
 * Methods of a depot:
 * - set(name, value)
 * - get(name [, default [, raw]])
 * - has(name)
 * - remove(name)
 * - clear()
 * - keys()
 * - values()
 * - name()
 * - filePath()
 * - password()
 *
 * A value keeps its type (string, number or boolean). A file has no password
 * unless password() creates one.
 *
 * @module depot
 * @usage
 * local depot = require( 'depot' )
 * local dp = depot()
 */

#include "depot.hpp"

#include <Includes/measure.hpp>
#include <lua.hpp>

#include <cstring>



namespace depot {



#define DEPOT_META "depot.meta"



/** First byte of a stored value. */
constexpr char kString  = 's';
constexpr char kNumber  = 'n';
constexpr char kBoolean = 'b';



static Measure *upMeasure( lua_State *L ) {
	return static_cast<Measure *>( lua_touserdata( L, lua_upvalueindex( 1 ) ) );
}



static Depot *checkDepot( lua_State *L ) {
	auto **ud = static_cast<Depot **>( luaL_checkudata( L, 1, DEPOT_META ) );
	luaL_argcheck( L, ud != nullptr && *ud != nullptr, 1, "Invalid Depot" );
	return *ud;
}



static std::string checkName( lua_State *L ) {
	size_t length    = 0;
	const char *name = luaL_checklstring( L, 2, &length );
	luaL_argcheck( L, length > 0, 2, "the name is empty" );
	return std::string( name, length );
}



/** Push `true`, or `false` and the reason. */
static int pushResult( lua_State *L, const char *error ) {
	lua_pushboolean( L, error == nullptr );

	if ( !error )
		return 1;

	lua_pushstring( L, error );
	return 2;
}



/**
 * @brief Push a stored value with its type.
 *
 * @param[in,out] L     Lua state.
 * @param[in]     value Type byte followed by the data.
 * @param[in]     raw   Push numbers and booleans as strings.
 * @return false, pushing nothing, when the value is not valid.
 */
static bool pushValue( lua_State *L, const std::string &value, bool raw ) {
	if ( value.empty() )
		return false;

	const char *data  = value.data() + 1;
	const size_t size = value.size() - 1;

	switch ( value[0] ) {
		case kString:
			lua_pushlstring( L, data, size );
			return true;

		case kNumber: {
			if ( size != sizeof( double ) )
				return false;

			double number = 0;
			std::memcpy( &number, data, sizeof( number ) );
			lua_pushnumber( L, number );

			if ( raw )
				lua_tolstring( L, -1, nullptr ); // converts in place

			return true;
		}

		case kBoolean:
			if ( size != 1 )
				return false;

			if ( raw )
				lua_pushstring( L, data[0] ? "true" : "false" );
			else
				lua_pushboolean( L, data[0] != 0 );

			return true;
	}

	return false;
}



/**
 * @brief Lua: d:set(name, value)
 *
 * Writes a string, number or boolean. A nil value deletes the name.
 *
 * @param L Lua state.
 * @return `true`, or `false` and the reason (`"locked"` without the password).
 *
 * @example
 * @code{.lua}
 * local ok, reason = dp:set( 'volume', 50 )
 * @endcode
 */
static int depot_set( lua_State *L ) {
	Depot *D               = checkDepot( L );
	const std::string name = checkName( L );

	luaL_argcheck( L, lua_gettop( L ) >= 3, 3, "a value is expected, nil deletes the name" );

	std::string value;

	switch ( lua_type( L, 3 ) ) {
		case LUA_TNIL:
			return pushResult( L, D->erase( name ) );

		case LUA_TSTRING: {
			size_t length    = 0;
			const char *text = lua_tolstring( L, 3, &length );
			value            = kString;
			value.append( text, length );
			break;
		}

		case LUA_TNUMBER: {
			const double number = lua_tonumber( L, 3 );
			value               = kNumber;
			value.append( reinterpret_cast<const char *>( &number ), sizeof( number ) );
			break;
		}

		case LUA_TBOOLEAN:
			value = kBoolean;
			value += static_cast<char>( lua_toboolean( L, 3 ) );
			break;

		default:
			return luaL_argerror( L, 3, "string, number, boolean or nil expected" );
	}

	return pushResult( L, D->write( name, value ) );
}



/**
 * @brief Lua: d:get(name [, default [, raw]])
 *
 * @param L Lua state.
 * @return The value with the type it was written with, or the default, or nil.
 *         With `raw` a number or boolean comes as a string.
 *
 * @example
 * @code{.lua}
 * local volume = dp:get( 'volume', 100 )
 * @endcode
 */
static int depot_get( lua_State *L ) {
	Depot *D               = checkDepot( L );
	const std::string name = checkName( L );

	const int argc = lua_gettop( L );
	const bool raw = ( argc >= 4 ) && lua_toboolean( L, 4 );

	const auto value = D->read( name );

	if ( value && pushValue( L, *value, raw ) )
		return 1;

	if ( D->has( name ) ) {
		const std::wstring message =
			L"[RainJIT:Depot] d:get() cannot read " + utf8_to_wstring( D->label + '\\' + name );
		RmLog( upMeasure( L )->rm, LOG_WARNING, message.c_str() );
	}

	if ( argc >= 3 )
		lua_pushvalue( L, 3 );
	else
		lua_pushnil( L );

	return 1;
}



/**
 * @brief Lua: d:has(name)
 *
 * @param L Lua state.
 * @return true if the name exists. False while the file is locked.
 */
static int depot_has( lua_State *L ) {
	Depot *D = checkDepot( L );
	lua_pushboolean( L, D->has( checkName( L ) ) );
	return 1;
}



/**
 * @brief Lua: d:remove(name)
 *
 * @param L Lua state.
 * @return `true`, or `false` and the reason.
 */
static int depot_remove( lua_State *L ) {
	Depot *D = checkDepot( L );
	return pushResult( L, D->erase( checkName( L ) ) );
}



/**
 * @brief Lua: d:clear()
 *
 * Deletes every name of the group.
 *
 * @param L Lua state.
 * @return `true`, or `false` and the reason.
 */
static int depot_clear( lua_State *L ) {
	Depot *D = checkDepot( L );
	return pushResult( L, D->clear() );
}



/**
 * @brief Lua: d:keys()
 *
 * @param L Lua state.
 * @return Array of the names of the group, in the order they were created.
 */
static int depot_keys( lua_State *L ) {
	Depot *D = checkDepot( L );

	lua_newtable( L );

	int index = 1;
	for ( const Depot::Item &item : D->entries() ) {
		lua_pushlstring( L, item.name.data(), item.name.size() );
		lua_rawseti( L, -2, index++ );
	}

	return 1;
}



/**
 * @brief Lua: d:values()
 *
 * @param L Lua state.
 * @return Array of the values of the group, in the order of keys().
 */
static int depot_values( lua_State *L ) {
	Depot *D = checkDepot( L );

	lua_newtable( L );

	int index = 1;
	for ( const Depot::Item &item : D->entries() ) {
		if ( pushValue( L, item.value, false ) )
			lua_rawseti( L, -2, index++ );
	}

	return 1;
}



static int depot_name( lua_State *L ) {
	Depot *D = checkDepot( L );
	lua_pushstring( L, D->label.c_str() );
	return 1;
}



static int depot_filePath( lua_State *L ) {
	Depot *D = checkDepot( L );
	lua_pushstring( L, wstring_to_utf8( D->filePath ).c_str() );
	return 1;
}



/**
 * @brief Lua: d:password()
 *
 * Opens the window that creates the password of the file, or asks for it when
 * the file is locked.
 *
 * @param L Lua state.
 * @return `true` when the window is open, or `false` and the reason.
 *
 * @example
 * @code{.lua}
 * -- [!CommandMeasure mScript "dp:password()"], with `dp` global
 * dp:password()
 * @endcode
 */
static int depot_password( lua_State *L ) {
	Depot *D = checkDepot( L );
	return pushResult( L, vault::askPassword( D->store, upMeasure( L ) ) );
}



static int depot_tostring( lua_State *L ) {
	Depot *D = checkDepot( L );
	lua_pushfstring( L, "depot<%s>", D->label.c_str() );
	return 1;
}



static int depot_gc( lua_State *L ) {
	auto **ud = static_cast<Depot **>( luaL_checkudata( L, 1, DEPOT_META ) );

	if ( *ud ) {
		delete *ud;
		*ud = nullptr;
	}

	return 0;
}



/** Read an optional string field of the options table at index 2. */
static std::string option( lua_State *L, const char *field ) {
	std::string result;

	if ( !lua_istable( L, 2 ) )
		return result;

	lua_getfield( L, 2, field );

	if ( !lua_isnil( L, -1 ) ) {
		if ( lua_type( L, -1 ) != LUA_TSTRING )
			luaL_error( L, "depot: '%s' must be a string", field );

		size_t length    = 0;
		const char *text = lua_tolstring( L, -1, &length );

		if ( std::strlen( text ) != length )
			luaL_error( L, "depot: '%s' has a NUL byte", field );

		result.assign( text, length );
	}

	lua_pop( L, 1 );
	return result;
}



/**
 * @brief Lua: depot([options])
 *
 * Creates a depot. When the file is locked, the password window is opened and,
 * before rain:init(), the measure is held until the file is unlocked.
 *
 * @param L Lua state.
 * @return 1 userdata.
 *
 * @example
 * @code{.lua}
 * local depot = require( 'depot' )
 *
 * local own    = depot()
 * local theme  = depot{ group = 'theme' }
 * local parent = depot{ skin = '..' }
 * local other  = depot{ config = 'ilistro', skin = 'calendar' }
 * @endcode
 */
static int constructor( lua_State *L ) {
	Measure *measure = upMeasure( L );

	if ( !lua_isnoneornil( L, 2 ) )
		luaL_checktype( L, 2, LUA_TTABLE );

	std::string config         = option( L, "config" );
	std::string skin           = option( L, "skin" );
	const std::string group    = option( L, "group" );
	const std::string filepath = option( L, "filepath" );

	const std::string root    = wstring_to_utf8( measure->var( L"ROOTCONFIG" ) );
	const std::string current = wstring_to_utf8( measure->var( L"CURRENTCONFIG" ) );
	const std::string own     = current.size() > root.size() + 1 ? current.substr( root.size() + 1 ) : "";

	if ( config.empty() )
		config = root;

	if ( skin.empty() )
		skin = own;

	else if ( skin == ".." ) {
		if ( own.empty() )
			return luaL_error( L, "depot: this skin has no parent" );

		const size_t slash = own.rfind( '\\' );
		skin               = slash == std::string::npos ? "" : own.substr( 0, slash );
	}

	else {
		std::replace( skin.begin(), skin.end(), '/', '\\' );

		while ( !skin.empty() && skin.back() == '\\' )
			skin.pop_back();
	}

	std::wstring file;

	if ( !filepath.empty() )
		file = measure->absPath( utf8_to_wstring( filepath ) );

	else if ( ::string::ToLowerCase( config ) == ::string::ToLowerCase( root ) )
		file = measure->var( L"@" ) + L".depot";

	else
		file = measure->var( L"SKINSPATH" ) + utf8_to_wstring( config ) + L"\\@Resources\\.depot";

	if ( file.empty() )
		return luaL_error( L, "depot: invalid file path" );

	/* create Lua userdata (null first, so __gc is safe if the constructor throws) */
	auto **ud = static_cast<Depot **>( lua_newuserdata( L, sizeof( Depot * ) ) );
	*ud       = nullptr;

	luaL_getmetatable( L, DEPOT_META );
	lua_setmetatable( L, -2 );

	*ud      = new Depot( config, skin, group, file );
	Depot *D = *ud;

	const kamoodb::Status status = D->probe();

	if ( status != kamoodb::Status::Ok && status != kamoodb::Status::NotFound ) {
		const std::wstring message = L"[RainJIT:Depot] constructor - cannot use " + D->filePath + L" (" +
		                             utf8_to_wstring( kamoodb::to_string( status ) ) + L")";

		RmLog( measure->rm, LOG_WARNING, message.c_str() );
	}

	else if ( D->locked() )
		vault::require( D->store, measure );

	return 1;
}



// clang-format off
static const luaL_Reg depot_methods[] = {
	{ "set",        depot_set      },
	{ "get",        depot_get      },
	{ "has",        depot_has      },
	{ "remove",     depot_remove   },
	{ "clear",      depot_clear    },
	{ "keys",       depot_keys     },
	{ "values",     depot_values   },
	{ "name",       depot_name     },
	{ "filePath",   depot_filePath },
	{ "password",   depot_password },
	{ "__tostring", depot_tostring },
	{ "__gc",       depot_gc       },
	{ nullptr,      nullptr        }
};
// clang-format on

} // namespace depot (internal helpers)



/**
 * @brief Lua module entry point for Depot.
 *
 * Called when Lua executes `require("depot")`.
 * Kept as `extern "C"` for semantic compatibility with Lua's module loader.
 *
 * @param L Lua state.
 * @return 1 (module table with __call metamethod).
 *
 * @note Requires a Measure* pointer as upvalue 1.
 */
extern "C" int luaopen_depot( lua_State *L ) {
	auto *measure = static_cast<Measure *>( lua_touserdata( L, lua_upvalueindex( 1 ) ) );

	luaL_newmetatable( L, DEPOT_META );

	lua_pushlightuserdata( L, measure );
	luaL_setfuncs( L, depot::depot_methods, 1 );

	/* enable method lookup: userdata → metatable */
	lua_pushvalue( L, -1 );
	lua_setfield( L, -2, "__index" );

	lua_pop( L, 1 );

	/* module table */
	lua_newtable( L );

	lua_newtable( L );
	lua_pushlightuserdata( L, measure );
	lua_pushcclosure( L, depot::constructor, 1 );
	lua_setfield( L, -2, "__call" );

	lua_setmetatable( L, -2 );

	return 1;
}



namespace depot {

	/**
	 * @brief Register the depot Lua module into package.preload.
	 *
	 * Consistent with xml::RegisterModule and html::RegisterModule.
	 *
	 * @param L       Lua state.
	 * @param measure Rainmeter measure context (passed as upvalue to luaopen_depot).
	 */
	void RegisterModule( lua_State *L, Measure *measure ) {
		lua_getglobal( L, "package" );
		lua_getfield( L, -1, "preload" );

		lua_pushlightuserdata( L, measure );
		lua_pushcclosure( L, luaopen_depot, 1 );

		lua_setfield( L, -2, "depot" );

		lua_pop( L, 2 );
	}

} // namespace depot
