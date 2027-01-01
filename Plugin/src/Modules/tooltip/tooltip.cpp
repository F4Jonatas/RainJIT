/**
 * @file tooltip.cpp
 * @brief Lua bindings for the Tooltip as a Lua module.
 * @license GPL v2.0 License
 *
 * Implements the Lua module for tooltip::Tooltip, allowing Lua scripts to
 * create and drive custom layered tooltips through `require("tooltip")`.
 *
 * @details
 * Each Tooltip instance is bound to a Lua userdata with the following methods:
 * - update(text [, options])
 * - destroy([fadeDuration])
 * - show()
 * - hide()
 * - move(x, y)
 * - size()
 * - isVisible()
 * - isHovered()
 * - hwnd()
 *
 * The module also has `escape( text )`, for text that must not be read as
 * Markdown. The `onlink` function of a tooltip is kept in the environment of
 * its userdata, so one that uses the tooltip does not keep it alive.
 *
 * Error handling: every C function does its C++ work in an inner helper that
 * reports failures through a trivially destructible ParseError. luaL_error is
 * raised only after the helper returned, so no C++ object with a destructor
 * is alive when Lua unwinds the stack.
 *
 * @module tooltip
 * @usage
 * local tooltip = require("tooltip")
 * local tt = tooltip("Hello", { title = "Info" })
 */

#include "tooltip.hpp"

#include "tooltip_markdown.hpp"
#include "tooltip_runtime.hpp"

#include <Includes/measure.hpp>
#include <lua.hpp>
#include <utils/strings.hpp>

#include <shellapi.h>

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cwchar>
#include <memory>
#include <string>
#include <utility>

#pragma comment( lib, "shell32.lib" )

namespace tooltip {



#define TOOLTIP_META "tooltip.meta"
#define TOOLTIP_KEEPER "tooltip.runtime"
// Weak table: Tooltip pointer -> userdata, for the calls that come from the window
#define TOOLTIP_OBJECTS "tooltip.objects"



	void Tooltip::anchor( lua_State *L, int index ) {
		unanchor();
		lua_pushvalue( L, index );
		Anchor = luaL_ref( L, LUA_REGISTRYINDEX );
	}



	void Tooltip::unanchor() noexcept {
		if ( State && Anchor != LUA_NOREF )
			luaL_unref( State, LUA_REGISTRYINDEX, Anchor );

		Anchor = LUA_NOREF;
	}



	/// @brief Writes one warning to the Rainmeter log.
	static void logWide( void *rm, const std::wstring &message ) {
		RmLog( rm, LOG_WARNING, ( L"[RainJIT:Tooltip] " + message ).c_str() );
	}



	/// @brief Hands an address to the browser. Nothing else is opened.
	static void openAddress( void *rm, const std::wstring &url ) {
		if ( _wcsnicmp( url.c_str(), L"http://", 7 ) != 0 && _wcsnicmp( url.c_str(), L"https://", 8 ) != 0 ) {
			logWide( rm, L"link not opened (only http and https): " + url );
			return;
		}

		ShellExecuteW( nullptr, L"open", url.c_str(), nullptr, nullptr, SW_SHOWNORMAL );
	}



	void Tooltip::onLink( void *context, const std::wstring &url ) noexcept {
		auto *tip = static_cast<Tooltip *>( context );

		if ( !tip || !tip->State )
			return;

		try {
			lua_State *L = tip->State;
			void *rm = tip->Rm;
			const int top = lua_gettop( L );

			lua_getfield( L, LUA_REGISTRYINDEX, TOOLTIP_OBJECTS );
			lua_pushlightuserdata( L, tip );
			lua_rawget( L, -2 );

			if ( lua_isuserdata( L, -1 ) ) {
				lua_getfenv( L, -1 );
				lua_getfield( L, -1, "onlink" );
			}

			if ( !lua_isfunction( L, -1 ) ) {
				lua_settop( L, top );
				openAddress( rm, url );
				return;
			}

			const std::string address = wstring_to_utf8( url );
			lua_pushlstring( L, address.c_str(), address.size() );

			// The function may destroy the tooltip: `tip` is not used after it
			if ( lua_pcall( L, 1, 0, 0 ) != 0 ) {
				const char *message = lua_tostring( L, -1 );
				logWide( rm, L"onlink: " + utf8_to_wstring( message ? message : "error" ) );
			}

			lua_settop( L, top );
		} catch ( ... ) {
		}
	}



	/// @brief False when `onlink` of the options table is not a function or false.
	static bool checkLink( lua_State *L, int options ) {
		lua_getfield( L, options, "onlink" );
		const bool ok = lua_isnil( L, -1 ) || lua_isfunction( L, -1 ) || ( lua_isboolean( L, -1 ) && !lua_toboolean( L, -1 ) );
		lua_pop( L, 1 );
		return ok;
	}



	/// @brief Keeps `onlink` of the options table at 3 in the userdata at @p index. false removes it.
	static void storeLink( lua_State *L, int index ) {
		if ( !lua_istable( L, 3 ) )
			return;

		lua_getfield( L, 3, "onlink" );

		if ( lua_isnil( L, -1 ) ) {
			lua_pop( L, 1 );
			return;
		}

		lua_getfenv( L, index );
		lua_insert( L, -2 );

		if ( !lua_isfunction( L, -1 ) ) {
			lua_pop( L, 1 );
			lua_pushnil( L );
		}

		lua_setfield( L, -2, "onlink" );
		lua_pop( L, 1 );
	}



	/// helpers
	static Tooltip *checkTooltip( lua_State *L, bool allowDestroyed = false ) {
		auto **ud = static_cast<Tooltip **>( luaL_checkudata( L, 1, TOOLTIP_META ) );
		luaL_argcheck( L, ud != nullptr && *ud != nullptr, 1, "Invalid tooltip" );

		Tooltip *t = *ud;

		if ( !allowDestroyed && !t->alive() )
			luaL_error( L, "tooltip has been destroyed" );

		return t;
	}



	/// @brief Writes a (possibly multi-line) warning to the Rainmeter log, one entry per line.
	static void logLines( Measure *measure, const std::string &warning ) {
		std::size_t pos = 0;

		while ( pos < warning.size() ) {
			std::size_t end = warning.find( '\n', pos );

			if ( end == std::string::npos )
				end = warning.size();

			if ( end > pos ) {
				const std::wstring message = L"[RainJIT:Tooltip] " + utf8_to_wstring( warning.substr( pos, end - pos ) );
				RmLog( measure->rm, LOG_WARNING, message.c_str() );
			}

			pos = end + 1;
		}
	}



	/// @brief Forwards a pending warning to the Rainmeter log.
	static void logWarning( Measure *measure, Tooltip *t ) {
		logLines( measure, t->takeWarning() );
	}



	/// @brief Reports option keys that are not recognized (usually a typo).
	static void logUnknown( Measure *measure, const std::string &unknown ) {
		if ( unknown.empty() )
			return;

		logLines( measure, "unknown option(s): " + unknown );
	}



	enum class TextArg {
		Keep,
		Set,
		Clear,
		Invalid
	};



	/**
	 * @brief Reads the text argument.
	 *
	 * - nil / none → Keep
	 * - string / number → Set
	 * - false → Clear
	 */
	static TextArg readText( lua_State *L, int idx, std::string &out ) {
		switch ( lua_type( L, idx ) ) {
		case LUA_TNONE:
		case LUA_TNIL:
			return TextArg::Keep;

		case LUA_TBOOLEAN:
			if ( lua_toboolean( L, idx ) )
				return TextArg::Invalid;

			out.clear();
			return TextArg::Clear;

		case LUA_TSTRING:
		case LUA_TNUMBER: {
			size_t len = 0;
			const char *s = lua_tolstring( L, idx, &len );
			out.assign( s, len );
			return TextArg::Set;
		}

		default:
			return TextArg::Invalid;
		}
	}



	static void createInner( lua_State *L, Measure *measure, Tooltip **slot, ParseError &err ) {
		std::string text;

		if ( readText( L, 2, text ) == TextArg::Invalid ) {
			err.set( "tooltip: text must be a string, number, nil or false" );
			return;
		}

		Options opts;
		Dirty dirty;
		std::string unknown;

		if ( lua_istable( L, 3 ) )
			opts.apply( L, 3, dirty, err, &unknown );
		else if ( !lua_isnoneornil( L, 3 ) )
			err.set( "tooltip: options must be a table" );

		if ( !err && lua_istable( L, 3 ) && !checkLink( L, 3 ) )
			err.set( "tooltip option 'onlink' must be a function or false" );

		if ( err )
			return;

		logUnknown( measure, unknown );

		auto tip = std::make_unique<Tooltip>();
		tip->State = measure->L;
		tip->Rm = measure->rm;
		tip->Win.Skin = measure->hwnd;

		const bool opened = tip->open( std::move( text ), std::move( opts ) );

		logWarning( measure, tip.get() );

		if ( !opened ) {
			err.set( "tooltip: failed to create the tooltip window" );
			return;
		}

		*slot = tip.release();
	}



	static void updateInner( lua_State *L, Measure *measure, Tooltip *t, ParseError &err ) {
		Options next = t->Opts;
		std::string text = t->Text;
		std::string unknown;
		Dirty dirty;

		dirty.Show = true;

		switch ( readText( L, 2, text ) ) {
		case TextArg::Invalid:
			err.set( "tooltip: text must be a string, number, nil or false" );
			return;

		case TextArg::Set:
		case TextArg::Clear:
			if ( text != t->Text )
				dirty.Render = true;
			break;

		case TextArg::Keep:
			break;
		}

		if ( lua_istable( L, 3 ) )
			next.apply( L, 3, dirty, err, &unknown );
		else if ( !lua_isnoneornil( L, 3 ) )
			err.set( "tooltip: options must be a table" );

		if ( !err && lua_istable( L, 3 ) && !checkLink( L, 3 ) )
			err.set( "tooltip option 'onlink' must be a function or false" );

		if ( err )
			return;

		logUnknown( measure, unknown );

		// Before the update is shown, so a click never reaches the old function
		storeLink( L, 1 );

		const bool ok = t->commit( std::move( next ), std::move( text ), dirty );

		logWarning( measure, t );

		if ( !ok )
			err.set( "tooltip: update failed" );
	}



	/**
	 * @brief Lua: tooltip(text [, options])
	 *
	 * Creates a tooltip and shows it immediately.
	 *
	 * @param L Lua state.
	 * @return 1 userdata representing the Tooltip instance.
	 *
	 * @pre Measure instance in upvalue 1.
	 * @param[in] text Body text (string, number, nil or false). May be omitted
	 *                 when an image is used.
	 * @param[in] options Optional options table. May be omitted entirely.
	 *
	 * @note Backdrop options: `backdrop` ("acrylic", "mica", "micaAlt", "none" or
	 *       false), `backdropCorner` ("round", "small", "none", "default"), `dark`
	 *       (true, false or "auto") and `backdropTint` (0xRRGGBBAA, acrylic only).
	 *       Acrylic uses SetWindowCompositionAttribute (Windows 10 1803+); mica
	 *       needs Windows 11 22H2+. The material is visible only where
	 *       `backgroundColor` is translucent (low alpha).
	 *
	 * @note `interactive = true` keeps the tooltip while the pointer is on it and
	 *       makes `[text](url)` links clickable. `onlink( url )` receives the
	 *       clicks, without it http and https addresses open in the browser.
	 *
	 * @note `fadeDuration` (ms) animates show, hide, the auto-hide timeout and
	 *       `destroy( fadeDuration )`. Unknown option keys are reported in the
	 *       Rainmeter log as a warning.
	 *
	 * @example
	 * @code{.lua}
	 * local tooltip = require("tooltip")
	 *
	 * -- no options needed
	 * local a = tooltip("Saved!")
	 *
	 * -- with options
	 * local b = tooltip("Saved!", { title = "Done", timeout = 2000 })
	 *
	 * -- acrylic, dark, translucent background
	 * local c = tooltip("Blur", {
	 *     backdrop        = "acrylic",
	 *     backdropCorner  = "round",
	 *     dark            = true,
	 *     backgroundColor = 0x20202040,
	 * })
	 * @endcode
	 */
	static int constructor( lua_State *L ) {
		auto *measure = static_cast<Measure *>( lua_touserdata( L, lua_upvalueindex( 1 ) ) );

		// Arguments are (module, text, options). Fix the stack at 3 slots first, so
		// omitted arguments are nil and the userdata pushed below never lands on
		// the options slot.
		lua_settop( L, 3 );

		// userdata first, so a failure below still leaves a GC-safe (null) object
		auto **ud = static_cast<Tooltip **>( lua_newuserdata( L, sizeof( Tooltip * ) ) );
		*ud = nullptr;

		luaL_getmetatable( L, TOOLTIP_META );
		lua_setmetatable( L, -2 );

		ParseError err;
		createInner( L, measure, ud, err );

		if ( err )
			return luaL_error( L, "%s", err.message );

		// An environment of its own for `onlink`, instead of the globals
		lua_newtable( L );
		lua_setfenv( L, 4 );
		storeLink( L, 4 );

		lua_getfield( L, LUA_REGISTRYINDEX, TOOLTIP_OBJECTS );
		lua_pushlightuserdata( L, *ud );
		lua_pushvalue( L, 4 );
		lua_rawset( L, -3 );
		lua_pop( L, 1 );

		// One reference per Lua state, so the engine is not restarted on every hover
		auto *held = static_cast<bool *>( lua_touserdata( L, lua_upvalueindex( 2 ) ) );

		if ( held && !*held )
			*held = Runtime::acquire();

		return 1;
	}



	/// @brief Releases the Runtime reference of the Lua state when it closes.
	static int keeper_gc( lua_State *L ) {
		auto *held = static_cast<bool *>( luaL_checkudata( L, 1, TOOLTIP_KEEPER ) );

		if ( *held ) {
			*held = false;
			Runtime::release();
		}

		return 0;
	}



	/**
	 * @brief Lua: tt:update(text [, options])
	 *
	 * Updates text and/or options and makes the tooltip visible.
	 * Options are merged with the previous ones. The bitmap is redrawn only when
	 * something visual changed; a pure position change just moves the window.
	 *
	 * @param L Lua state.
	 * @return Always 0 (no return values).
	 *
	 * @param[in] text nil keeps the text, false clears it.
	 * @param[in] options Optional options table (false removes optional entries).
	 *
	 * @example
	 * @code{.lua}
	 * tt:update("New text")
	 * tt:update(nil, { x = 100, y = 100 })   -- move only
	 * tt:update(nil, { title = false })      -- remove the title
	 * @endcode
	 */
	static int tooltip_update( lua_State *L ) {
		auto *measure = static_cast<Measure *>( lua_touserdata( L, lua_upvalueindex( 1 ) ) );
		Tooltip *t = checkTooltip( L );

		ParseError err;
		updateInner( L, measure, t, err );

		if ( err )
			return luaL_error( L, "%s", err.message );

		return 0;
	}



	/**
	 * @brief Lua: tt:destroy([fadeDuration])
	 *
	 * Destroys the window and releases every resource. Idempotent.
	 * Without an argument the tooltip is destroyed at once; with a fade duration
	 * (milliseconds) it fades out first, even if the script drops the object.
	 * Calling `show()` or `update()` during the fade cancels the destruction.
	 *
	 * @param L Lua state.
	 * @return Always 0 (no return values).
	 *
	 * @param[in] fadeDuration Optional fade-out time in milliseconds (nil, false or 0 = immediate).
	 *
	 * @example
	 * @code{.lua}
	 * tt:destroy()        -- immediate
	 * tt:destroy( 200 )   -- fades out for 200 ms, then destroys
	 * @endcode
	 */
	static int tooltip_destroy( lua_State *L ) {
		Tooltip *t = checkTooltip( L, true );

		double ms = 0.0;

		if ( lua_type( L, 2 ) == LUA_TNUMBER )
			ms = lua_tonumber( L, 2 );
		else if ( !lua_isnoneornil( L, 2 ) && !( lua_type( L, 2 ) == LUA_TBOOLEAN && !lua_toboolean( L, 2 ) ) )
			return luaL_argerror( L, 2, "number expected (fade duration in ms)" );

		t->unanchor();
		t->close( static_cast<std::uint32_t>( ( std::clamp )( ms, 0.0, 60000.0 ) ) );

		if ( t->alive() )
			t->anchor( L, 1 );

		return 0;
	}



	/**
	 * @brief Lua: tt:show()
	 *
	 * Shows the tooltip again and restarts the auto-hide timer.
	 */
	static int tooltip_show( lua_State *L ) {
		Tooltip *t = checkTooltip( L );
		t->show();
		return 0;
	}



	/**
	 * @brief Lua: tt:hide()
	 *
	 * Hides the tooltip without destroying it.
	 */
	static int tooltip_hide( lua_State *L ) {
		Tooltip *t = checkTooltip( L );
		t->hide();
		return 0;
	}



	/**
	 * @brief Lua: tt:move(x, y)
	 *
	 * Moves the tooltip to an absolute screen position without redrawing.
	 * Use `update(nil, { x = false, y = false })` to follow the cursor again.
	 *
	 * @param[in] x Screen X (number).
	 * @param[in] y Screen Y (number).
	 */
	static int tooltip_move( lua_State *L ) {
		auto *measure = static_cast<Measure *>( lua_touserdata( L, lua_upvalueindex( 1 ) ) );
		Tooltip *t = checkTooltip( L );

		const double x = luaL_checknumber( L, 2 );
		const double y = luaL_checknumber( L, 3 );

		luaL_argcheck( L, std::isfinite( x ), 2, "finite number expected" );
		luaL_argcheck( L, std::isfinite( y ), 3, "finite number expected" );

		// Same range as the x / y options
		t->moveTo( static_cast<int>( ( std::clamp )( x, -1.0e6, 1.0e6 ) ), static_cast<int>( ( std::clamp )( y, -1.0e6, 1.0e6 ) ) );
		logWarning( measure, t );

		return 0;
	}



	/**
	 * @brief Lua: tt:size() → number, number | nil
	 *
	 * @return Width and height in screen pixels, tail included, or nil when the
	 *         tooltip was destroyed. Known even while it is hidden or waiting.
	 */
	static int tooltip_size( lua_State *L ) {
		Tooltip *t = checkTooltip( L, true );

		if ( !t->alive() ) {
			lua_pushnil( L );
			return 1;
		}

		lua_pushinteger( L, t->Canvas.Width );
		lua_pushinteger( L, t->Canvas.Height );
		return 2;
	}



	/**
	 * @brief Lua: tt:isVisible() → boolean
	 */
	static int tooltip_isVisible( lua_State *L ) {
		Tooltip *t = checkTooltip( L, true );
		lua_pushboolean( L, t->alive() && t->visible() );
		return 1;
	}



	/**
	 * @brief Lua: tt:isHovered() → boolean
	 *
	 * @return True while the pointer is on an interactive tooltip.
	 */
	static int tooltip_isHovered( lua_State *L ) {
		Tooltip *t = checkTooltip( L, true );
		lua_pushboolean( L, t->alive() && t->Win.hovered() );
		return 1;
	}



	/**
	 * @brief Lua: tooltip.escape(text) → string
	 *
	 * @return The text with a backslash before every Markdown mark.
	 *
	 * @example
	 * @code{.lua}
	 * popup:update( '- [' .. tooltip.escape( title ) .. '](' .. url .. ')' )
	 * @endcode
	 */
	static int tooltip_escape( lua_State *L ) {
		size_t len = 0;
		const char *text = luaL_checklstring( L, 1, &len );

		const std::string escaped = markdown::escape( std::string_view( text, len ) );
		lua_pushlstring( L, escaped.c_str(), escaped.size() );
		return 1;
	}



	/**
	 * @brief Lua: tt:hwnd() → number|nil
	 *
	 * @return The native window handle, or nil when the tooltip was destroyed.
	 */
	static int tooltip_hwnd( lua_State *L ) {
		Tooltip *t = checkTooltip( L, true );

		if ( !t->alive() ) {
			lua_pushnil( L );
			return 1;
		}

		lua_pushnumber( L, static_cast<lua_Number>( reinterpret_cast<uintptr_t>( t->Win.Handle ) ) );
		return 1;
	}



	/**
	 * @brief Garbage collector for the Tooltip Lua object.
	 *
	 * Destroys the window and frees the Tooltip, so no Finalize hook is needed.
	 */
	static int tooltip_gc( lua_State *L ) {
		auto **ud = static_cast<Tooltip **>( luaL_checkudata( L, 1, TOOLTIP_META ) );

		if ( *ud ) {
			delete *ud;
			*ud = nullptr;
		}

		return 0;
	}



	static int tooltip_tostring( lua_State *L ) {
		auto **ud = static_cast<Tooltip **>( luaL_checkudata( L, 1, TOOLTIP_META ) );

		if ( ud && *ud && ( *ud )->alive() )
			lua_pushfstring( L, "tooltip<%p>", static_cast<void *>( ( *ud )->Win.Handle ) );
		else
			lua_pushstring( L, "tooltip<destroyed>" );

		return 1;
	}



	// clang-format off
static const luaL_Reg tooltip_methods[] = {
	{ "update",     tooltip_update     },
	{ "destroy",    tooltip_destroy    },
	{ "show",       tooltip_show       },
	{ "hide",       tooltip_hide       },
	{ "move",       tooltip_move       },
	{ "size",       tooltip_size       },
	{ "isVisible",  tooltip_isVisible  },
	{ "isHovered",  tooltip_isHovered  },
	{ "hwnd",       tooltip_hwnd       },
	{ "__gc",       tooltip_gc         },
	{ "__tostring", tooltip_tostring   },
	{ nullptr,      nullptr            }
};
	// clang-format on



} // namespace tooltip




/**
 * @brief Lua module entry point for Tooltip.
 *
 * Called when Lua executes `require("tooltip")`.
 * Kept as `extern "C"` for semantic compatibility with Lua's module loader.
 *
 * @param L Lua state.
 * @return 1 (module table with __call metamethod).
 *
 * @note Requires a Measure* pointer as upvalue 1.
 */
extern "C" int luaopen_tooltip( lua_State *L ) {
	auto *measure = static_cast<Measure *>( lua_touserdata( L, lua_upvalueindex( 1 ) ) );

	luaL_newmetatable( L, TOOLTIP_META );

	/* methods + metamethods, all sharing the Measure* upvalue */
	lua_pushlightuserdata( L, measure );
	luaL_setfuncs( L, tooltip::tooltip_methods, 1 );

	/* enable method lookup: userdata → metatable */
	lua_pushvalue( L, -1 );
	lua_setfield( L, -2, "__index" );

	lua_pop( L, 1 );

	if ( luaL_newmetatable( L, TOOLTIP_KEEPER ) ) {
		lua_pushcfunction( L, tooltip::keeper_gc );
		lua_setfield( L, -2, "__gc" );
	}

	lua_pop( L, 1 );

	lua_getfield( L, LUA_REGISTRYINDEX, TOOLTIP_OBJECTS );

	if ( lua_isnil( L, -1 ) ) {
		lua_newtable( L );
		lua_newtable( L );
		lua_pushliteral( L, "v" );
		lua_setfield( L, -2, "__mode" );
		lua_setmetatable( L, -2 );
		lua_setfield( L, LUA_REGISTRYINDEX, TOOLTIP_OBJECTS );
	}

	lua_pop( L, 1 );

	/* module table */
	lua_newtable( L );

	lua_pushcfunction( L, tooltip::tooltip_escape );
	lua_setfield( L, -2, "escape" );

	lua_newtable( L );
	lua_pushlightuserdata( L, measure );

	auto *held = static_cast<bool *>( lua_newuserdata( L, sizeof( bool ) ) );
	*held = false;
	luaL_getmetatable( L, TOOLTIP_KEEPER );
	lua_setmetatable( L, -2 );

	lua_pushcclosure( L, tooltip::constructor, 2 );
	lua_setfield( L, -2, "__call" );

	lua_setmetatable( L, -2 );

	return 1;
}



namespace tooltip {

	/**
	 * @brief Register the tooltip Lua module into package.preload.
	 *
	 * Consistent with depot::RegisterModule, xml::RegisterModule and
	 * html::RegisterModule.
	 *
	 * @param L    Lua state.
	 * @param measure Rainmeter measure context (passed as upvalue to luaopen_tooltip).
	 */
	void RegisterModule( lua_State *L, Measure *measure ) {
		lua_getglobal( L, "package" );
		lua_getfield( L, -1, "preload" );

		lua_pushlightuserdata( L, measure );
		lua_pushcclosure( L, luaopen_tooltip, 1 );

		lua_setfield( L, -2, "tooltip" );

		lua_pop( L, 2 );
	}

} // namespace tooltip
