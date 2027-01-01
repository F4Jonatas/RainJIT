/**
 * @file vault.hpp
 * @brief Optional master password of a depot file and the measures waiting for it.
 * @license GPL v2.0 License
 *
 * A file has no password until the user creates one. From then on every value
 * is encrypted with a random data key, and that key is stored in the file
 * encrypted with the master password. The password is typed once, in a window
 * of the plugin, and the data key is kept in memory until the process ends.
 *
 * A measure that uses a locked depot before rain:init() is held: rain:init()
 * and rain:update() only run after the password.
 *
 * All functions must be called from the main thread.
 */

#pragma once

#include <memory>
#include <optional>

#include "crypto.hpp"

struct Measure;



namespace depot {

struct Store;

namespace vault {

/** How the values of a file are protected. */
struct Access {
	/// @brief The file has a password that was not typed yet.
	bool locked = false;

	/// @brief Set when the file has a password and it was typed.
	std::optional<crypto::Key> key;
};



/**
 * @brief Protection of an open database.
 *
 * @param[in] store Open database.
 * @return Not locked and without key when the file has no password.
 *
 * @pre The mutex of the store is held and the database is open.
 */
Access access( Store &store );



/**
 * @brief Ask for the password of a locked file.
 *
 * Opens the window when it is not open yet. A measure that did not run
 * rain:init() is held until the file is unlocked.
 *
 * @param[in] store   Locked database.
 * @param[in] measure Measure that uses it.
 */
void require( const std::shared_ptr<Store> &store, Measure *measure );



/**
 * @brief Open the window to create the password of a file, or to type it.
 *
 * No measure is held.
 *
 * @param[in] store   Database of the file.
 * @param[in] measure Measure that asks.
 * @return nullptr when the window is open, otherwise the reason.
 */
const char *askPassword( const std::shared_ptr<Store> &store, Measure *measure );



/**
 * @brief Remove a measure from the waiting lists.
 *
 * Must be called from Finalize().
 *
 * @param[in] measure Measure being destroyed.
 */
void forget( Measure *measure );

} // namespace vault
} // namespace depot
