/**
 * @file lfs_stats.hpp
 * @brief Folder size and file counts, optionally on a worker thread.
 * @license GPL v2.0 License
 */

#pragma once

#include <Includes/measure.hpp>

namespace lfs {

	/**
	 * @brief Add `stats` to the module table on top of the stack.
	 *
	 * @param L       Lua state.
	 * @param measure Measure that owns the scans.
	 */
	void RegisterStats( lua_State *L, Measure *measure );

	/**
	 * @brief Cancel the scans of a Measure. Must run before lua_close.
	 *
	 * @param measure Measure being finalized.
	 */
	void Cleanup( Measure *measure );

} // namespace lfs
