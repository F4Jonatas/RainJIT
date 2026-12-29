/**
 * @file timer.hpp
 * @brief Native `timer` module: on-demand timers that run on the main thread.
 * @license GPL v2.0 License
 *
 * @code{.lua}
 * local timer = require( 'timer' )
 *
 * local clock = timer.every( 100, function( dt, elapsed, count )
 * 	if count >= 50 then
 * 		return false
 * 	end
 * end )
 *
 * clock:play()
 * @endcode
 *
 * Names and behavior follow the `Animation` object of the Web Animations API
 * where it applies. Every time is in milliseconds.
 */

#pragma once

#include <Includes/measure.hpp>

namespace timer {

	/**
	 * @brief Register the module into package.preload.
	 *
	 * @param L       Lua state.
	 * @param measure Measure context that owns the timers.
	 */
	void RegisterModule( lua_State *L, Measure *measure );

	/**
	 * @brief Stop every timer of a Measure and release the Windows objects.
	 *
	 * Must be called before lua_close().
	 *
	 * @param measure Measure context.
	 */
	void Cleanup( Measure *measure );

} // namespace timer
