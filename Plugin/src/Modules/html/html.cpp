/**
 * @file html.cpp
 * @brief HTML Lua module entry.
 * @license GPL v2.0 License
 *
 * Provides:
 * html.parse()
 *
 * Registers:
 * HtmlDocument
 * HtmlNode
 * HtmlNodeList
 */

#include "html.hpp"

#include "html_document.hpp"
#include "html_node.hpp"
#include "html_nodelist.hpp"

#include <Includes/measure.hpp>
#include <Utils/strings.hpp>
#include <gumbo.h>

#include <string>
#include <string_view>

namespace html {

	/* ============================================================
		Internal logging helper
	============================================================ */

	static void HtmlLog( lua_State *L, int level, const char *msg ) {
#ifdef __RAINMETERAPI_H__
		lua_getfield( L, LUA_REGISTRYINDEX, "__html_measure" );
		Measure *measure = static_cast<Measure *>( lua_touserdata( L, -1 ) );
		lua_pop( L, 1 );
		if ( measure && measure->rm )
			RmLog( measure->rm, level, utf8_to_wstring( msg ).c_str() );
#else
		(void)L;
		(void)level;
		(void)msg;
#endif
	}



	/* ============================================================
		html.parse(html_string)
	============================================================ */

	/**
	 * @brief C++ entry point of `html.parse()`; see html.hpp.
	 */
	bool Parse( lua_State *L, std::string_view text, std::string &err ) {
		// Metatables are created only when missing, so this is cheap after the first call.
		luaL_getmetatable( L, "HtmlDocument" );
		const bool haveMeta = lua_istable( L, -1 );
		lua_pop( L, 1 );
		if ( !haveMeta ) {
			CreateDocumentMeta( L );
			CreateNodeMeta( L );
			CreateNodeListMeta( L );
		}

		HtmlDocument *doc = static_cast<HtmlDocument *>( lua_newuserdata( L, sizeof( HtmlDocument ) ) );
		doc->output = gumbo_parse_with_options( &kGumboDefaultOptions, text.data() ? text.data() : "", text.size() );

		if ( !doc->output ) {
			lua_pop( L, 1 ); // remove userdata
			err = "html.parse() failed - gumbo returned nullptr";
			return false;
		}

		luaL_getmetatable( L, "HtmlDocument" );
		lua_setmetatable( L, -2 );
		return true;
	}



	/**
	 * @brief Parse HTML string into HtmlDocument.
	 *
	 * @return HtmlDocument userdata on success, nil + errmsg on failure.
	 */
	static int html_parse( lua_State *L ) {
		size_t len;
		const char *htmlStr = luaL_checklstring( L, 1, &len );

		std::string err;
		if ( !Parse( L, std::string_view( htmlStr, len ), err ) ) {
			HtmlLog( L, LOG_WARNING, ( "[RainJIT:HTML] " + err ).c_str() );
			lua_pushnil( L );
			lua_pushlstring( L, err.data(), err.size() );
			return 2;
		}

		return 1;
	}



	/* ============================================================
		luaopen_html
	============================================================ */

	static int luaopen_html( lua_State *L ) {
		/* Create metatables */
		CreateDocumentMeta( L );
		CreateNodeMeta( L );
		CreateNodeListMeta( L );

		/* Create module table */
		lua_newtable( L );

		lua_pushcfunction( L, html_parse );
		lua_setfield( L, -2, "parse" );

		return 1;
	}



	/* ============================================================
		RegisterModule
	============================================================ */

	void RegisterModule( lua_State *L, Measure *measure ) {
		// Store Measure* in the Lua registry so binding functions can log via RmLog.
		lua_pushlightuserdata( L, static_cast<void *>( measure ) );
		lua_setfield( L, LUA_REGISTRYINDEX, "__html_measure" );

		lua_getglobal( L, "package" );
		lua_getfield( L, -1, "preload" );
		lua_pushcfunction( L, luaopen_html );
		lua_setfield( L, -2, "html" );
		lua_pop( L, 2 );
	}

} // namespace html
