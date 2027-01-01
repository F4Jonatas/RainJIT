/**
 * @file lfs_list.hpp
 * @brief Folder contents with their details, optionally on a worker thread.
 * @license GPL v2.0 License
 */

#pragma once

#include <Includes/measure.hpp>

namespace lfs {

	/**
	 * @brief Add `list` to the module table on top of the stack.
	 *
	 * @param L       Lua state.
	 * @param measure Measure that owns the scans.
	 */
	void RegisterList( lua_State *L, Measure *measure );

} // namespace lfs
