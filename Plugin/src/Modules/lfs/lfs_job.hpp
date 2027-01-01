/**
 * @file lfs_job.hpp
 * @brief Background scans of the `lfs` module (`stats` and `list`).
 * @license GPL v2.0 License
 *
 * A job runs on its own thread, which never touches Lua: it fills data guarded
 * by the job mutex and posts a message to a message-only window, whose
 * procedure runs on the main thread and calls the Lua callback. Jobs are found
 * by id, so a late message for a cancelled job is ignored. Each worker holds a
 * reference to the DLL until it exits.
 */

#pragma once

#include <Includes/measure.hpp>

#include <atomic>
#include <memory>
#include <mutex>
#include <string>

namespace lfs {

	struct Job {
		virtual ~Job() = default;

		/**
		 * @brief The scan. Runs on the worker thread.
		 */
		virtual void run() = 0;

		/**
		 * @brief Push the arguments of one callback call. Runs on the main thread.
		 *
		 * @param L    Lua state.
		 * @param last Set to true when the job is over.
		 * @param more Set to true when data is left for another call.
		 * @return Number of values pushed, 0 to skip the call.
		 */
		virtual int push( lua_State *L, bool &last, bool &more ) = 0;

		/**
		 * @brief Ask the main thread to call push(). Safe from the worker.
		 */
		void notify() const;

		std::atomic<bool> cancel{ false };
		std::mutex mutex; ///< Guards what the worker and the main thread share.

		// Main thread only.
		Measure *measure = nullptr;
		lua_State *L = nullptr;
		int callback = -2; ///< LUA_NOREF

		// Set before the thread starts.
		HWND window = nullptr;
		WPARAM id = 0;
	};


	/**
	 * @brief Create the metatable of the object returned by a job.
	 *
	 * @param L Lua state.
	 */
	void RegisterJobType( lua_State *L );

	/**
	 * @brief Start the worker of a job.
	 *
	 * @param L        Lua state of the caller.
	 * @param job      Job to run.
	 * @param measure  Measure that owns it, may be null.
	 * @param callback Stack index of the Lua function.
	 * @return Number of Lua results: the job object, or nil and a message.
	 */
	int StartJob( lua_State *L, const std::shared_ptr<Job> &job, Measure *measure, int callback );

	/**
	 * @brief Cancel the scans of a Measure. Must run before lua_close.
	 *
	 * @param measure Measure being finalized.
	 */
	void Cleanup( Measure *measure );

	/**
	 * @brief Absolute path without the long path prefix.
	 */
	std::wstring FullPath( const std::wstring &path );

	/**
	 * @brief Prefix an absolute path so it may exceed MAX_PATH.
	 */
	std::wstring LongPath( const std::wstring &full );

} // namespace lfs
