/**
 * @file depot.hpp
 * @brief Key-value accessor bound to a group, stored in a KamooDB file.
 * @license GPL v2.0 License
 *
 * @details
 * - All strings exposed to Lua are UTF-8
 * - A record is named `config \0 skin \0 group \0 name`, so a viewer can list
 *   the content of a file
 * - Every part of that name ignores the case and is stored in upper case, the
 *   values are kept as written
 * - Names and values are encoded, nothing is readable in the file
 *   (crypto::encode); with a password the values are encrypted (see vault.hpp)
 * - All Depot objects that point to the same file share ONE open database
 *   (KamooDB opens its file exclusively), guarded by a mutex
 * - The file is opened lazily; reads never create it
 * - An old INI file found at the same path is renamed to `<name>.legacy` and a
 *   fresh database is created (no data is deleted, no automatic migration)
 */

#pragma once

#include <algorithm>
#include <cwctype>
#include <filesystem>
#include <fstream>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <system_error>
#include <utility>
#include <vector>

#include <kamoodb.h>
#include <utils/strings.hpp>

#include "crypto.hpp"
#include "vault.hpp"

struct lua_State;
struct Measure;



namespace depot {

/**
 * @brief Upper case of a part of a record name, the same on every machine.
 *
 * @param text UTF-8 text, it may hold NUL bytes.
 * @return The text in upper case, unchanged when it is not valid UTF-8.
 */
inline std::string upper( const std::string &text ) {
	const int size   = static_cast<int>( text.size() );
	const int length = MultiByteToWideChar( CP_UTF8, MB_ERR_INVALID_CHARS, text.data(), size, nullptr, 0 );

	if ( length == 0 )
		return text;

	std::wstring wide( static_cast<size_t>( length ), L'\0' );
	MultiByteToWideChar( CP_UTF8, MB_ERR_INVALID_CHARS, text.data(), size, wide.data(), length );

	std::wstring changed( wide.size(), L'\0' );
	LCMapStringW( LOCALE_INVARIANT, LCMAP_UPPERCASE, wide.data(), length, changed.data(), length );

	const int bytes = WideCharToMultiByte( CP_UTF8, 0, changed.data(), length, nullptr, 0, nullptr, nullptr );

	std::string result( static_cast<size_t>( bytes ), '\0' );
	WideCharToMultiByte( CP_UTF8, 0, changed.data(), length, result.data(), bytes, nullptr, nullptr );

	return result;
}



/**
 * @struct Store
 * @brief One open KamooDB file shared by every Depot that points to it.
 *
 * All members must be used with @ref Store::mutex held.
 */
struct Store {

	/// @brief The database.
	kamoodb::Database db;

	/// @brief Serializes every access to #db (KamooDB is not thread safe).
	std::mutex mutex;

	/// @brief Database file path.
	std::filesystem::path path;

	/// @brief Result of the last open attempt.
	kamoodb::Status status = kamoodb::Status::NotOpen;



	/**
	 * @brief Constructs a Store for a file (the file is not opened yet).
	 * @param p Database file path.
	 */
	explicit Store( std::filesystem::path p ) : path( std::move( p ) ) {}



	/**
	 * @brief Checks whether an existing file looks like an old INI file.
	 *
	 * Only files that start with `[` or `;` (after an optional BOM and
	 * whitespace) are considered INI files, so unrelated files are never moved.
	 *
	 * @return true if the file looks like an INI file.
	 */
	bool looksLikeIni() const noexcept {
		try {
			std::ifstream in( path, std::ios::binary );
			if ( !in )
				return false;

			char raw[256];
			in.read( raw, sizeof( raw ) );
			std::string head( raw, static_cast<size_t>( in.gcount() ) );

			// UTF-8 BOM
			if ( head.size() >= 3 && head.compare( 0, 3, "\xEF\xBB\xBF" ) == 0 )
				head.erase( 0, 3 );

			// UTF-16 LE BOM - drop it and the interleaved NUL bytes
			else if ( head.size() >= 2 && head.compare( 0, 2, "\xFF\xFE" ) == 0 ) {
				head.erase( 0, 2 );
				head.erase( std::remove( head.begin(), head.end(), '\0' ), head.end() );
			}

			for ( char c : head ) {
				if ( c == ' ' || c == '\t' || c == '\r' || c == '\n' )
					continue;

				return c == '[' || c == ';';
			}
		} catch ( ... ) {
		}

		return false;
	}



	/**
	 * @brief Moves an old INI file out of the way (`<name>.legacy[N]`).
	 * @return true if the file was renamed.
	 */
	bool quarantine() noexcept {
		try {
			for ( int i = 0; i < 1000; ++i ) {
				std::filesystem::path target = path;
				target += i == 0 ? L".legacy" : ( L".legacy" + std::to_wstring( i ) );

				std::error_code ec;
				if ( std::filesystem::exists( target, ec ) )
					continue;

				std::filesystem::rename( path, target, ec );
				return !ec;
			}
		} catch ( ... ) {
		}

		return false;
	}



	/**
	 * @brief Makes sure the database is open.
	 *
	 * @param create When false a missing file is not created (read access).
	 * @return true if the database is open.
	 *
	 * @pre #mutex is held.
	 */
	bool ensure( bool create ) noexcept {
		if ( db.is_open() )
			return true;

		try {
			kamoodb::Options o;
			o.create = create;

			if ( create && path.has_parent_path() ) {
				std::error_code ec;
				std::filesystem::create_directories( path.parent_path(), ec );
			}

			status = db.open( path, o );

			if ( status == kamoodb::Status::BadFormat && looksLikeIni() && quarantine() )
				status = db.open( path, o );

		} catch ( ... ) {
			status = kamoodb::Status::IoError;
		}

		return status == kamoodb::Status::Ok;
	}
};



/**
 * @struct Registry
 * @brief Process-wide table that hands out one Store per file.
 */
struct Registry {

	/// @brief Protects #stores.
	std::mutex mutex;

	/// @brief Open stores by normalized path. Entries expire with their last Depot.
	std::map<std::wstring, std::weak_ptr<Store>> stores;



	/**
	 * @brief Gets the process-wide registry.
	 */
	static Registry &instance() {
		static Registry registry;
		return registry;
	}



	/**
	 * @brief Normalizes a path for use as a registry key (absolute, lexically
	 *        normal, lower case, `\` separators).
	 */
	static std::wstring normalize( const std::filesystem::path &p ) {
		std::error_code ec;

		std::filesystem::path abs = std::filesystem::absolute( p, ec );
		if ( ec )
			abs = p;

		std::wstring key = abs.lexically_normal().wstring();
		for ( wchar_t &c : key ) {
			if ( c == L'/' )
				c = L'\\';

			c = static_cast<wchar_t>( std::towlower( static_cast<wint_t>( c ) ) );
		}

		return key;
	}



	/**
	 * @brief Gets the shared Store for a file, creating it if needed.
	 * @param p Database file path.
	 */
	std::shared_ptr<Store> acquire( const std::filesystem::path &p ) {
		const std::wstring key = normalize( p );

		std::lock_guard<std::mutex> lock( mutex );

		auto it = stores.find( key );
		if ( it != stores.end() ) {
			if ( auto live = it->second.lock() )
				return live;
		}

		auto fresh = std::make_shared<Store>( p );
		stores[key] = fresh;

		// Drop dead entries so the map cannot grow without bound.
		for ( auto i = stores.begin(); i != stores.end(); ) {
			if ( i->second.expired() )
				i = stores.erase( i );
			else
				++i;
		}

		return fresh;
	}
};



/**
 * @struct Depot
 * @brief Key-value accessor bound to one config, skin and group.
 *
 * The values given and returned are plain; they are encoded, or encrypted, on
 * the way to the file. While a file with password is locked nothing is read and
 * nothing is written. The error of a write is a static string, nullptr on
 * success.
 */
struct Depot {

	/**
	 * @struct Item
	 * @brief One record of the group (see Depot::entries()).
	 */
	struct Item {

		/// @brief Insertion sequence, used to keep the original order.
		std::uint64_t seq;

		/// @brief Variable name (UTF-8).
		std::string name;

		/// @brief Plain value.
		std::string value;
	};



	/// @brief `config\skin\group`, for messages and `tostring()`.
	std::string label;

	/// @brief Start of the record names of this group.
	std::string prefix;

	/// @brief Database file path as UTF-16.
	std::wstring filePath;

	/// @brief Shared database of the file.
	std::shared_ptr<Store> store;



	/**
	 * @brief Constructs a Depot. The file is not touched.
	 *
	 * @param config Root config (UTF-8).
	 * @param skin   Skin folder below the root config, may be empty (UTF-8).
	 * @param group  Group chosen by the script, may be empty (UTF-8).
	 * @param file   Database file path.
	 */
	Depot( const std::string &config, const std::string &skin, const std::string &group, std::wstring file ) :
		filePath( std::move( file ) ),
		store( Registry::instance().acquire( std::filesystem::path( filePath ) ) ) {
		label = upper( config );

		if ( !skin.empty() )
			label += '\\' + upper( skin );

		if ( !group.empty() )
			label += '\\' + upper( group );

		prefix = upper( config );
		prefix += '\0';
		prefix += upper( skin );
		prefix += '\0';
		prefix += upper( group );
		prefix += '\0';
	}



	/**
	 * @brief Opens the database now and reports why it cannot be used.
	 *
	 * @return Status::Ok, Status::NotFound (created on the first write), or the
	 *         failure reason.
	 */
	kamoodb::Status probe() const noexcept {
		std::lock_guard<std::mutex> lock( store->mutex );

		if ( store->ensure( false ) )
			return kamoodb::Status::Ok;

		return store->status;
	}



	/** @return Name of a record as it is stored in the file. */
	std::string record( const std::string &name ) const {
		return crypto::encode( prefix + upper( name ) );
	}



	/**
	 * @brief Checks whether the file has a password that was not typed yet.
	 */
	bool locked() const {
		std::lock_guard<std::mutex> lock( store->mutex );

		return store->ensure( false ) && vault::access( *store ).locked;
	}



	/**
	 * @brief Reads a value.
	 *
	 * @param name Variable name.
	 * @return The value, nullopt when missing, locked or unreadable.
	 */
	std::optional<std::string> read( const std::string &name ) const {
		std::lock_guard<std::mutex> lock( store->mutex );

		if ( !store->ensure( false ) )
			return std::nullopt;

		const vault::Access access = vault::access( *store );
		if ( access.locked )
			return std::nullopt;

		const std::string id = record( name );
		const auto stored    = store->db.get( id );

		if ( !stored )
			return std::nullopt;

		if ( access.key )
			return crypto::open( *access.key, *stored, id );

		return crypto::encode( *stored );
	}



	/**
	 * @brief Writes a value.
	 *
	 * @param name  Variable name, not empty.
	 * @param value Value.
	 * @return nullptr on success, otherwise the reason.
	 */
	const char *write( const std::string &name, const std::string &value ) const {
		std::lock_guard<std::mutex> lock( store->mutex );

		// Open before asking about the password: never write blind
		if ( !store->ensure( true ) )
			return kamoodb::to_string( store->status );

		const vault::Access access = vault::access( *store );
		if ( access.locked )
			return "locked";

		const std::string id = record( name );
		const auto stored    = access.key ? crypto::seal( *access.key, value, id )
		                                  : std::optional<std::string>( crypto::encode( value ) );

		if ( !stored )
			return "encryption failed";

		const kamoodb::Status status = store->db.put( id, *stored );

		return status == kamoodb::Status::Ok ? nullptr : kamoodb::to_string( status );
	}



	/**
	 * @brief Deletes a value. A missing name is not an error.
	 *
	 * @param name Variable name, not empty.
	 * @return nullptr on success, otherwise the reason.
	 */
	const char *erase( const std::string &name ) const {
		std::lock_guard<std::mutex> lock( store->mutex );

		if ( !store->ensure( false ) )
			return store->status == kamoodb::Status::NotFound ? nullptr : kamoodb::to_string( store->status );

		if ( vault::access( *store ).locked )
			return "locked";

		const kamoodb::Status status = store->db.del( record( name ) );

		if ( status == kamoodb::Status::Ok || status == kamoodb::Status::NotFound )
			return nullptr;

		return kamoodb::to_string( status );
	}



	/**
	 * @brief Deletes every value of the group.
	 *
	 * @return nullptr on success, otherwise the reason.
	 */
	const char *clear() const {
		std::lock_guard<std::mutex> lock( store->mutex );

		if ( !store->ensure( false ) )
			return store->status == kamoodb::Status::NotFound ? nullptr : kamoodb::to_string( store->status );

		if ( vault::access( *store ).locked )
			return "locked";

		// KamooDB refuses mutations while iterating: collect first, delete after.
		std::vector<std::string> doomed;
		const std::string start = crypto::encode( prefix );

		store->db.for_each( [&]( const kamoodb::Entry &e ) {
			if ( e.key.starts_with( start ) )
				doomed.emplace_back( e.key );
		} );

		for ( const std::string &id : doomed ) {
			const kamoodb::Status status = store->db.del( id );

			if ( status != kamoodb::Status::Ok && status != kamoodb::Status::NotFound )
				return kamoodb::to_string( status );
		}

		return nullptr;
	}



	/**
	 * @brief Checks whether a name exists. False while the file is locked.
	 *
	 * @param name Variable name.
	 */
	bool has( const std::string &name ) const {
		std::lock_guard<std::mutex> lock( store->mutex );

		return store->ensure( false ) && !vault::access( *store ).locked && store->db.has( record( name ) );
	}



	/**
	 * @brief Lists the group in insertion order.
	 *
	 * @return Items, empty while the file is locked.
	 */
	std::vector<Item> entries() const {
		std::vector<Item> items;
		std::lock_guard<std::mutex> lock( store->mutex );

		if ( !store->ensure( false ) )
			return items;

		const vault::Access access = vault::access( *store );
		if ( access.locked )
			return items;

		const std::string start = crypto::encode( prefix );

		store->db.for_each( [&]( const kamoodb::Entry &e ) {
			if ( !e.key.starts_with( start ) )
				return;

			auto value = access.key ? crypto::open( *access.key, e.value, e.key )
			                        : std::optional<std::string>( crypto::encode( e.value ) );

			if ( value )
				items.push_back( Item { e.seq, crypto::encode( e.key ).substr( prefix.size() ), std::move( *value ) } );
		} );

		std::sort( items.begin(), items.end(), []( const Item &a, const Item &b ) {
			return a.seq < b.seq;
		} );

		return items;
	}
};

} // namespace depot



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
extern "C" int luaopen_depot( lua_State *L );



namespace depot {

/**
 * @brief Register the depot Lua module into package.preload.
 *
 * Allows the embedded depot module to be loaded via `require("depot")`
 * from any Lua script without depending on external files.
 *
 * Consistent with xml::RegisterModule and html::RegisterModule.
 *
 * @param L       Lua state.
 * @param measure Rainmeter measure context (passed as upvalue to luaopen_depot).
 *
 * @example
 * @code{.lua}
 * local depot = require( 'depot' )
 * local dp = depot{ group = 'theme' }
 *
 * function rain:init()
 *     dp:set( 'color', '#FF8800' )
 *     local color = dp:get( 'color' )
 * end
 * @endcode
 */
void RegisterModule( lua_State *L, Measure *measure );

} // namespace depot
