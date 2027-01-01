/**
 * @file kamoodb.h
 * @brief KamooDB - embeddable, single-file, memory-mapped key-value store.
 * @license GPL v2.0 License
 *
 * C++20, header-only, structs only. Backends: Win32 file mapping (primary)
 * and POSIX mmap (used for testing on other platforms).
 *
 * @details
 * - Keys and values are arbitrary byte strings (length-prefixed, NUL safe).
 * - The whole file is mapped as one contiguous view; every reference inside
 *   the file is a byte offset, so the view can be remapped when the file grows.
 * - Open-addressing hash table (linear probing, tombstones, power-of-two
 *   capacity) whose slots point to records stored in a first-fit heap with
 *   an address-ordered, coalescing free list.
 * - Records keep an insertion sequence number, so enumeration order can be
 *   restored by the caller.
 * - The file is opened exclusively (Win32 share mode 0 / POSIX flock).
 * - A dirty flag marks unclean shutdowns; the next open runs verify() and
 *   reclaims orphaned blocks.
 *
 * @warning There is no write-ahead log. A process crash keeps the data (the OS
 *          owns the mapped pages) but cannot undo a half-finished operation;
 *          verify() detects structural damage and reports Status::Corrupt.
 * @warning A Database object is NOT thread safe. Serialize access externally.
 * @warning Views passed to put() must not point into the mapped file.
 *
 * @example
 * @code{.cpp}
 * kamoodb::Database db;
 * if ( db.open( "data.kdb" ) == kamoodb::Status::Ok ) {
 *     db.put( "key", "value" );
 *     auto v = db.get( "key" );   // std::optional<std::string>
 *     db.del( "key" );
 * }
 * @endcode
 *
 * ---------------------------------------------------------------------------
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; version 2 of the License.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License along
 * with this program; if not, write to the Free Software Foundation, Inc.,
 * 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
 *
 * ---------------------------------------------------------------------------
 *
 * Third-party notice (preserved as required by the MIT License):
 *
 * This file is derived from KamooDB (include/kamoodb.h), https://github.com/jweinst1/KamooDB
 *
 * MIT License
 *
 * Copyright (c) 2024 Josh Weinstein
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */

#pragma once

#include <algorithm>
#include <bit>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <filesystem>
#include <limits>
#include <optional>
#include <string>
#include <string_view>
#include <type_traits>
#include <vector>

#if defined( _WIN32 )
	#ifndef WIN32_LEAN_AND_MEAN
		#define WIN32_LEAN_AND_MEAN
	#endif
	#ifndef NOMINMAX
		#define NOMINMAX
	#endif
	#include <windows.h>
#else
	#include <cerrno>
	#include <fcntl.h>
	#include <sys/file.h>
	#include <sys/mman.h>
	#include <sys/stat.h>
	#include <unistd.h>
#endif

namespace kamoodb {

static_assert( std::endian::native == std::endian::little, "KamooDB file format is little-endian only" );



/* ========================================================================== */
/*  Status, options, constants                                                */
/* ========================================================================== */

/**
 * @brief Result codes returned by every fallible operation.
 */
enum struct Status : int {
	Ok = 0,     ///< Success.
	NotFound,   ///< Key (or file) does not exist.
	InvalidArg, ///< Empty key, key/value too large, etc.
	IoError,    ///< Operating system I/O failure.
	NoSpace,    ///< Disk full or address space exhausted.
	BadFormat,  ///< File is not a KamooDB v2 file (wrong magic/version).
	Corrupt,    ///< Structural damage detected inside the file.
	Locked,     ///< File is open in another handle/process.
	Busy,       ///< Mutation attempted while iterating.
	NotOpen     ///< Database is not open.
};

/**
 * @brief Human readable name of a Status.
 * @param s Status code.
 * @return Static string, never null.
 */
[[nodiscard]] inline const char *to_string( Status s ) noexcept {
	switch ( s ) {
		case Status::Ok:         return "Ok";
		case Status::NotFound:   return "NotFound";
		case Status::InvalidArg: return "InvalidArg";
		case Status::IoError:    return "IoError";
		case Status::NoSpace:    return "NoSpace";
		case Status::BadFormat:  return "BadFormat";
		case Status::Corrupt:    return "Corrupt";
		case Status::Locked:     return "Locked";
		case Status::Busy:       return "Busy";
		case Status::NotOpen:    return "NotOpen";
	}
	return "Unknown";
}

/**
 * @brief Open options.
 *
 * Replaces the original `dbcfg` (page size / store type). Pages no longer
 * exist: the file is a single mapped view, so the Windows 64 KiB mapping
 * granularity no longer constrains the format.
 */
struct Options {
	/// Initial size of a newly created file (rounded up to 4 KiB, minimum 4 KiB).
	std::uint64_t initial_size = 64 * 1024;
	/// Create the file when it does not exist.
	bool create = true;
	/// Refuse to share the file with other handles/processes.
	bool exclusive = true;
	/// Flush the view after every mutating call (slow, survives power loss).
	bool sync_on_write = false;
	/// Run a full verification on every open (otherwise only after an unclean shutdown).
	bool verify = false;
	/// Give unused tail space back to the filesystem on close.
	bool trim_on_close = true;
};

/**
 * @brief Read-only view of one stored key/value pair.
 *
 * Views are only valid inside the enumeration callback.
 */
struct Entry {
	std::string_view key;   ///< Key bytes.
	std::string_view value; ///< Value bytes.
	std::uint64_t    seq;   ///< Insertion sequence (kept when a value is updated).
};

/**
 * @brief Snapshot of internal counters (see Database::stats()).
 */
struct Stats {
	std::uint64_t count;          ///< Live items.
	std::uint64_t tombstones;     ///< Deleted slots still occupying the table.
	std::uint64_t table_capacity; ///< Number of hash slots.
	std::uint64_t file_size;      ///< Mapped file size in bytes.
	std::uint64_t free_bytes;     ///< Bytes inside free heap blocks.
};

inline constexpr char          kMagic[8]     = { 'K', 'A', 'M', 'O', 'O', 'D', 'B', '2' };
inline constexpr std::uint32_t kVersion      = 2;
inline constexpr std::uint64_t kHeaderSize   = 128;
inline constexpr std::uint64_t kAlign        = 16;
inline constexpr std::uint64_t kBlockHeader  = 16; ///< {u64 block size, u64 tag-or-next}
inline constexpr std::uint64_t kMinBlock     = 16;
inline constexpr std::uint64_t kRecHeader    = 16; ///< {u32 key len, u32 value len, u64 seq}
inline constexpr std::uint64_t kSlotSize     = 16; ///< {u64 record offset, u32 hash, u32 reserved}
inline constexpr std::uint64_t kAllocTag     = ~std::uint64_t{ 0 };
inline constexpr std::uint64_t kSlotEmpty    = 0;
inline constexpr std::uint64_t kSlotTomb     = 1;
inline constexpr std::uint64_t kMinTableCap  = 16;
inline constexpr std::uint64_t kMaxTableCap  = std::uint64_t{ 1 } << 30;
inline constexpr std::size_t   kMaxKeyLen    = std::size_t{ 1 } << 16;
inline constexpr std::size_t   kMaxValueLen  = std::size_t{ 1 } << 30;
inline constexpr std::uint64_t kGrowStep     = 64 * 1024;
inline constexpr std::uint64_t kMaxGrow      = 64ull * 1024 * 1024;
inline constexpr std::uint64_t kMaxFileSize  = sizeof( void * ) >= 8 ? ( 1ull << 40 ) : ( 1ull << 30 );
inline constexpr std::uint32_t kFlagDirty    = 1;

/**
 * @brief Byte offsets of the header fields (all little-endian, 8-byte aligned).
 *
 * The original layout placed an int64 at offset 20 (unaligned); every field
 * here sits on its natural alignment.
 */
struct Hdr {
	static constexpr std::uint64_t magic       = 0;  ///< char[8]
	static constexpr std::uint64_t version     = 8;  ///< u32
	static constexpr std::uint64_t header_size = 12; ///< u32
	static constexpr std::uint64_t count       = 16; ///< u64 live items
	static constexpr std::uint64_t tombs       = 24; ///< u64 tombstones
	static constexpr std::uint64_t table_off   = 32; ///< u64 payload offset of the slot array
	static constexpr std::uint64_t table_cap   = 40; ///< u64 slot count (power of two)
	static constexpr std::uint64_t free_head   = 48; ///< u64 first free block (0 = none)
	static constexpr std::uint64_t next_seq    = 56; ///< u64 next insertion sequence
	static constexpr std::uint64_t flags       = 64; ///< u32
};

/**
 * @brief Round @p v up to a multiple of power-of-two @p a.
 */
[[nodiscard]] constexpr std::uint64_t align_up( std::uint64_t v, std::uint64_t a ) noexcept {
	return ( v + a - 1 ) & ~( a - 1 );
}

/**
 * @brief 32-bit hash of a byte string (FNV-1a 64 folded + murmur3 finalizer).
 *
 * Original: hash_djb2 / hash_djb2_n.
 * Fix: bytes are hashed as unsigned (the original mixed a signed `char`, so
 * the hash differed between platforms) and the hash is stable on disk.
 *
 * @param s Bytes to hash.
 * @return Hash value.
 */
[[nodiscard]] inline std::uint32_t hash_bytes( std::string_view s ) noexcept {
	std::uint64_t h = 0xcbf29ce484222325ull;
	for ( unsigned char c : s ) {
		h ^= c;
		h *= 0x100000001b3ull;
	}
	auto x = static_cast<std::uint32_t>( h ^ ( h >> 32 ) );
	x ^= x >> 16;
	x *= 0x85ebca6bu;
	x ^= x >> 13;
	x *= 0xc2b2ae35u;
	x ^= x >> 16;
	return x;
}



/* ========================================================================== */
/*  MappedFile: one contiguous read/write view of a file                      */
/* ========================================================================== */

/**
 * @brief Whole-file memory mapping with bounds-checked accessors.
 *
 * Replaces the original `dbfile` (per-page mmap). Every access goes through
 * load/store/ptr/view, which validate the range and raise `fault` instead of
 * touching memory outside the view.
 */
struct MappedFile {
	std::filesystem::path path;      ///< Path given to open().
	unsigned char        *base = nullptr; ///< First byte of the view (null when not mapped).
	std::uint64_t         size = 0;       ///< Size of the view in bytes.
	std::uint64_t         file_len = 0;   ///< Current length of the file on disk.
	mutable bool          fault = false;  ///< Set when an out-of-range access was detected.

#if defined( _WIN32 )
	HANDLE file_handle = INVALID_HANDLE_VALUE; ///< CreateFileW handle.
	HANDLE map_handle  = nullptr;              ///< CreateFileMappingW handle.
#else
	int fd = -1; ///< POSIX descriptor.
#endif

	MappedFile() = default;
	MappedFile( const MappedFile & ) = delete;
	MappedFile &operator=( const MappedFile & ) = delete;
	~MappedFile() { close(); }

	/** @return true when a view is mapped. */
	[[nodiscard]] bool is_open() const noexcept { return base != nullptr; }

	/**
	 * @brief Overflow-safe range check against the view size.
	 */
	[[nodiscard]] bool in_range( std::uint64_t off, std::uint64_t len ) const noexcept {
		return len <= size && off <= size - len;
	}

	/**
	 * @brief Pointer to @p len bytes at @p off, or nullptr (and fault) if out of range.
	 */
	[[nodiscard]] unsigned char *ptr( std::uint64_t off, std::uint64_t len ) const noexcept {
		if ( !in_range( off, len ) ) {
			fault = true;
			return nullptr;
		}
		return base + off;
	}

	/**
	 * @brief Read a trivially copyable value (unaligned-safe).
	 * @return The value, or a zero value (and fault) when out of range.
	 */
	template <class T>
	[[nodiscard]] T load( std::uint64_t off ) const noexcept {
		static_assert( std::is_trivially_copyable_v<T> );
		T v{};
		if ( !in_range( off, sizeof( T ) ) ) {
			fault = true;
			return v;
		}
		std::memcpy( &v, base + off, sizeof( T ) );
		return v;
	}

	/**
	 * @brief Write a trivially copyable value (unaligned-safe, ignored and faulted when out of range).
	 */
	template <class T>
	void store( std::uint64_t off, T v ) noexcept {
		static_assert( std::is_trivially_copyable_v<T> );
		if ( !in_range( off, sizeof( T ) ) ) {
			fault = true;
			return;
		}
		std::memcpy( base + off, &v, sizeof( T ) );
	}

	/**
	 * @brief Bounds-checked string_view into the mapping (empty + fault on error).
	 */
	[[nodiscard]] std::string_view view( std::uint64_t off, std::uint64_t len ) const noexcept {
		const unsigned char *p = ptr( off, len );
		if ( p == nullptr )
			return {};
		return { reinterpret_cast<const char *>( p ), static_cast<std::size_t>( len ) };
	}

	/**
	 * @brief Open (and optionally create) a file and map it completely.
	 *
	 * Original: dbfile_open / create_init_file.
	 * Fix: every system call is checked; a zero-length file is extended before
	 * mapping; the file is locked exclusively when requested.
	 *
	 * @param p       File path.
	 * @param o       Options.
	 * @param created Set to true when a new, empty file was created.
	 * @return Status::Ok, NotFound, Locked, IoError or NoSpace.
	 */
	Status open( const std::filesystem::path &p, const Options &o, bool &created ) {
		close();
		path    = p;
		fault   = false;
		created = false;

#if defined( _WIN32 )
		const DWORD share = o.exclusive ? 0 : ( FILE_SHARE_READ | FILE_SHARE_WRITE );
		file_handle = CreateFileW( p.c_str(), GENERIC_READ | GENERIC_WRITE, share, nullptr,
			o.create ? OPEN_ALWAYS : OPEN_EXISTING,
			FILE_ATTRIBUTE_NORMAL | FILE_FLAG_RANDOM_ACCESS, nullptr );

		if ( file_handle == INVALID_HANDLE_VALUE ) {
			const DWORD e = GetLastError();
			if ( e == ERROR_SHARING_VIOLATION || e == ERROR_LOCK_VIOLATION )
				return Status::Locked;
			if ( e == ERROR_FILE_NOT_FOUND || e == ERROR_PATH_NOT_FOUND )
				return Status::NotFound;
			return Status::IoError;
		}

		LARGE_INTEGER li{};
		if ( !GetFileSizeEx( file_handle, &li ) ) {
			close();
			return Status::IoError;
		}
		file_len = static_cast<std::uint64_t>( li.QuadPart );
#else
		fd = ::open( p.c_str(), O_RDWR | ( o.create ? O_CREAT : 0 ) | O_CLOEXEC, 0600 );
		if ( fd < 0 )
			return errno == ENOENT ? Status::NotFound : Status::IoError;

		if ( o.exclusive && ::flock( fd, LOCK_EX | LOCK_NB ) != 0 ) {
			const int e = errno;
			close();
			return e == EWOULDBLOCK ? Status::Locked : Status::IoError;
		}

		struct stat st{};
		if ( ::fstat( fd, &st ) != 0 ) {
			close();
			return Status::IoError;
		}
		file_len = static_cast<std::uint64_t>( st.st_size );
#endif

		if ( file_len == 0 ) {
			created = true;
			const std::uint64_t target = align_up( ( std::max )( o.initial_size, std::uint64_t{ 4096 } ), 4096 );
			if ( target > kMaxFileSize || !set_len( target ) ) {
				close();
				return Status::NoSpace;
			}
		}

		if ( file_len > kMaxFileSize ) {
			close();
			return Status::NoSpace;
		}

		const Status s = map_view( file_len );
		if ( s != Status::Ok )
			close();
		return s;
	}

	/**
	 * @brief Grow or shrink the file and remap the view.
	 *
	 * Every pointer obtained before this call is invalid afterwards.
	 * On failure the previous size is restored when possible; if even that
	 * fails the file is left unmapped (is_open() == false).
	 *
	 * Original: dbfile_grow.
	 * Fix: checks every call, no leaked page table, file length and mapping
	 * stay consistent.
	 */
	Status resize( std::uint64_t new_size ) {
		if ( !is_open() )
			return Status::NotOpen;
		if ( new_size > kMaxFileSize )
			return Status::NoSpace;

		const std::uint64_t old = size;
		unmap_view();

		if ( !set_len( new_size ) ) {
			if ( map_view( old ) != Status::Ok )
				return Status::IoError;
			return Status::NoSpace;
		}

		const Status s = map_view( new_size );
		if ( s != Status::Ok ) {
			( void )set_len( old );
			( void )map_view( old );
			return s;
		}
		return Status::Ok;
	}

	/**
	 * @brief Push dirty pages to the file.
	 * @param durable Also ask the OS to flush its file buffers to disk.
	 *
	 * Original: dbfile_sync_page (called page by page, only from one writer).
	 */
	Status flush( bool durable ) noexcept {
		if ( !is_open() )
			return Status::NotOpen;
#if defined( _WIN32 )
		if ( !FlushViewOfFile( base, 0 ) )
			return Status::IoError;
		if ( durable && !FlushFileBuffers( file_handle ) )
			return Status::IoError;
#else
		( void )durable;
		if ( ::msync( base, static_cast<std::size_t>( size ), MS_SYNC ) != 0 )
			return Status::IoError;
#endif
		return Status::Ok;
	}

	/**
	 * @brief Flush, unmap and close the file.
	 * @param truncate_to When non-zero and smaller than the file, the file is cut to this length.
	 *
	 * Original: dbfile_close (unmapped never-mapped pages, never flushed or freed memory).
	 */
	void close( std::uint64_t truncate_to = 0 ) noexcept {
		if ( base != nullptr )
			( void )flush( true );
		unmap_view();

#if defined( _WIN32 )
		if ( file_handle != INVALID_HANDLE_VALUE ) {
			if ( truncate_to != 0 && truncate_to < file_len )
				( void )set_len( truncate_to );
			CloseHandle( file_handle );
			file_handle = INVALID_HANDLE_VALUE;
		}
#else
		if ( fd >= 0 ) {
			if ( truncate_to != 0 && truncate_to < file_len )
				( void )set_len( truncate_to );
			::close( fd );
			fd = -1;
		}
#endif
		file_len = 0;
	}

	/* Platform primitives below are implementation details of this struct
	 * (public only because the project uses plain structs). Do not call them
	 * from outside. */

	/**
	 * @brief Set the length of the file on disk (reserves space when growing).
	 */
	bool set_len( std::uint64_t len ) noexcept {
#if defined( _WIN32 )
		LARGE_INTEGER li{};
		li.QuadPart = static_cast<LONGLONG>( len );
		if ( !SetFilePointerEx( file_handle, li, nullptr, FILE_BEGIN ) )
			return false;
		if ( !SetEndOfFile( file_handle ) )
			return false;
#else
		if ( len > file_len ) {
			// Reserve blocks now: a sparse file would raise SIGBUS later when the disk is full.
			const int r = ::posix_fallocate( fd, 0, static_cast<off_t>( len ) );
			if ( r != 0 && r != EOPNOTSUPP && r != EINVAL )
				return false;
			if ( r != 0 && ::ftruncate( fd, static_cast<off_t>( len ) ) != 0 )
				return false;
		}
		else if ( ::ftruncate( fd, static_cast<off_t>( len ) ) != 0 )
			return false;
#endif
		file_len = len;
		return true;
	}

	/**
	 * @brief Create the mapping object and the view for the first @p len bytes.
	 */
	Status map_view( std::uint64_t len ) noexcept {
		if ( len == 0 || len > static_cast<std::uint64_t>( ( std::numeric_limits<std::size_t>::max )() ) )
			return Status::NoSpace;
#if defined( _WIN32 )
		map_handle = CreateFileMappingW( file_handle, nullptr, PAGE_READWRITE,
			static_cast<DWORD>( len >> 32 ), static_cast<DWORD>( len & 0xFFFFFFFFull ), nullptr );
		if ( map_handle == nullptr )
			return Status::NoSpace;

		void *v = MapViewOfFile( map_handle, FILE_MAP_READ | FILE_MAP_WRITE, 0, 0, static_cast<SIZE_T>( len ) );
		if ( v == nullptr ) {
			CloseHandle( map_handle );
			map_handle = nullptr;
			return Status::NoSpace;
		}
#else
		void *v = ::mmap( nullptr, static_cast<std::size_t>( len ), PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0 );
		if ( v == MAP_FAILED )
			return Status::NoSpace;
#endif
		base = static_cast<unsigned char *>( v );
		size = len;
		return Status::Ok;
	}

	/**
	 * @brief Drop the view (size becomes 0 so stale accessors fail their range check).
	 */
	void unmap_view() noexcept {
#if defined( _WIN32 )
		if ( base != nullptr )
			UnmapViewOfFile( base );
		if ( map_handle != nullptr ) {
			CloseHandle( map_handle );
			map_handle = nullptr;
		}
#else
		if ( base != nullptr )
			::munmap( base, static_cast<std::size_t>( size ) );
#endif
		base = nullptr;
		size = 0;
	}
};



/* ========================================================================== */
/*  Database                                                                  */
/* ========================================================================== */

/**
 * @brief Result of Database::verify().
 */
struct VerifyReport {
	Status        status     = Status::Ok; ///< Ok, Corrupt or NotOpen.
	std::uint64_t blocks     = 0;          ///< Heap blocks walked.
	std::uint64_t free_blocks = 0;         ///< Free heap blocks.
	std::uint64_t live       = 0;          ///< Live items found in the table.
	std::uint64_t tombstones = 0;          ///< Tombstones found in the table.
	std::uint64_t orphans    = 0;          ///< Allocated blocks referenced by nothing.
	std::uint64_t reclaimed  = 0;          ///< Orphans returned to the free list (repair only).
	bool          repaired   = false;      ///< Counters, free list or orphans were fixed.
};

/**
 * @brief The key-value database.
 *
 * File layout (all integers little-endian, every block 16-byte aligned):
 * @code
 * [ header 128 B ][ block ][ block ] ... [ block ]      (blocks tile the file)
 *
 * block   = { u64 size (incl. 16 B header), u64 tag } + payload
 *           tag == kAllocTag  -> allocated
 *           otherwise         -> free, tag is the offset of the next free block
 * record  = block with payload { u32 key_len, u32 value_len, u64 seq, key, value }
 * table   = block with payload of table_cap slots { u64 record block offset, u32 hash, u32 0 }
 *           record offset 0 = empty, 1 = tombstone
 * @endcode
 *
 * Original: struct database. The hash blocks / space blocks / page_vec
 * machinery was replaced because it could not be repaired in place (see the
 * accompanying patch for the full list of fixed defects).
 */
struct Database {
	MappedFile            file;           ///< The mapped file.
	Options               opts{};         ///< Options given to open().
	mutable std::uint32_t iterating = 0;  ///< Non-zero while for_each() runs.

	static constexpr std::uint64_t npos = ~std::uint64_t{ 0 }; ///< "No slot" marker.

	/**
	 * @brief Result of a table probe.
	 */
	struct Probe {
		bool          found = false; ///< Key exists.
		std::uint64_t idx   = npos;  ///< Slot index of the key when found.
		std::uint64_t ins   = npos;  ///< First reusable slot (tombstone or empty) seen.
	};

	/**
	 * @brief RAII marker that blocks mutation while enumerating.
	 */
	struct IterGuard {
		const Database &db;
		explicit IterGuard( const Database &d ) noexcept : db( d ) { ++db.iterating; }
		~IterGuard() { --db.iterating; }
		IterGuard( const IterGuard & ) = delete;
		IterGuard &operator=( const IterGuard & ) = delete;
	};

	Database() = default;
	Database( const Database & ) = delete;
	Database &operator=( const Database & ) = delete;
	~Database() { close(); }



	/* ---------------------------------------------------------------------- */
	/*  Internal helpers                                                      */
	/* ---------------------------------------------------------------------- */

	/** @brief Read a u64 at @p off. */
	[[nodiscard]] std::uint64_t rd64( std::uint64_t off ) const noexcept { return file.load<std::uint64_t>( off ); }

	/** @brief Write a u64 at @p off. */
	void wr64( std::uint64_t off, std::uint64_t v ) noexcept { file.store<std::uint64_t>( off, v ); }

	/**
	 * @brief Translate a pending range fault into Status::Corrupt.
	 */
	[[nodiscard]] Status check( Status s ) const noexcept {
		if ( file.fault ) {
			file.fault = false;
			return Status::Corrupt;
		}
		return s;
	}

	/**
	 * @brief Like check(), and flushes when sync_on_write is set and the call mutated data.
	 */
	[[nodiscard]] Status done( Status s, bool mutated ) noexcept {
		s = check( s );
		if ( s == Status::Ok && mutated && opts.sync_on_write )
			return file.flush( true );
		return s;
	}

	/** @brief Point the free list (or the header) at @p next, coming from @p prev. */
	void link_free( std::uint64_t prev, std::uint64_t next ) noexcept {
		if ( prev == 0 )
			wr64( Hdr::free_head, next );
		else
			wr64( prev + 8, next );
	}

	/**
	 * @brief Insert a block into the address-ordered free list, merging with neighbours.
	 *
	 * Original: database_deallocate_storage (appended to an unordered list and
	 * never merged, so the file fragmented forever).
	 */
	void free_insert( std::uint64_t off, std::uint64_t sz ) noexcept {
		std::uint64_t prev  = 0;
		std::uint64_t cur   = rd64( Hdr::free_head );
		std::uint64_t guard = file.size / kAlign + 2;

		while ( cur != 0 && cur < off ) {
			if ( guard-- == 0 || !file.in_range( cur, kBlockHeader ) ) {
				file.fault = true;
				return;
			}
			prev = cur;
			cur  = rd64( cur + 8 );
		}

		// Overlap with a neighbour means a double free or a damaged list.
		if ( cur != 0 && ( cur == off || off + sz > cur ) ) {
			file.fault = true;
			return;
		}
		if ( prev != 0 && prev + rd64( prev ) > off ) {
			file.fault = true;
			return;
		}

		std::uint64_t next = cur;
		if ( cur != 0 && off + sz == cur ) {
			sz += rd64( cur );
			next = rd64( cur + 8 );
		}

		if ( prev != 0 && prev + rd64( prev ) == off ) {
			wr64( prev, rd64( prev ) + sz );
			wr64( prev + 8, next );
		}
		else {
			wr64( off, sz );
			wr64( off + 8, next );
			link_free( prev, off );
		}
	}

	/**
	 * @brief Return an allocated block to the heap.
	 * @param off Block offset (as returned by alloc()).
	 */
	void free_block( std::uint64_t off ) noexcept {
		if ( !file.in_range( off, kBlockHeader ) || rd64( off + 8 ) != kAllocTag ) {
			file.fault = true;
			return;
		}
		const std::uint64_t sz = rd64( off );
		if ( sz < kMinBlock || ( sz % kAlign ) != 0 || !file.in_range( off, sz ) ) {
			file.fault = true;
			return;
		}
		free_insert( off, sz );
	}

	/**
	 * @brief Extend the file so that at least @p need contiguous bytes become free.
	 *
	 * Original: dbfile_grow (leaked the page table, ignored write() errors and
	 * grew by single pages).
	 */
	Status grow_heap( std::uint64_t need ) noexcept {
		const std::uint64_t old = file.size;
		std::uint64_t step = ( std::max )( { need, ( std::min )( old, kMaxGrow ), kGrowStep } );
		step = align_up( step, 4096 );

		if ( step > kMaxFileSize || old > kMaxFileSize - step )
			return Status::NoSpace;

		const Status s = file.resize( old + step );
		if ( s != Status::Ok )
			return s;

		free_insert( old, step );
		return Status::Ok;
	}

	/**
	 * @brief First-fit allocation of a block with @p payload usable bytes.
	 *
	 * Original: database_allocate_storage / database_find_space_*. Fixes: offsets
	 * are 64-bit byte offsets (no page/offset overflow in _shift_storage_ptr),
	 * the loop terminates when the disk is full, and the remainder of a split
	 * block stays on the list.
	 *
	 * @param payload Bytes needed after the 16-byte block header.
	 * @param st      Set to the failure reason when 0 is returned.
	 * @return Block offset, or 0 on failure.
	 */
	std::uint64_t alloc( std::uint64_t payload, Status &st ) noexcept {
		st = Status::Ok;
		if ( payload > kMaxFileSize ) {
			st = Status::NoSpace;
			return 0;
		}
		const std::uint64_t total = align_up( payload + kBlockHeader, kAlign );

		for ( int attempt = 0; attempt < 2; ++attempt ) {
			std::uint64_t prev  = 0;
			std::uint64_t cur   = rd64( Hdr::free_head );
			std::uint64_t guard = file.size / kAlign + 2;

			while ( cur != 0 ) {
				if ( guard-- == 0 || !file.in_range( cur, kBlockHeader ) ) {
					st = Status::Corrupt;
					return 0;
				}
				const std::uint64_t bsz  = rd64( cur );
				const std::uint64_t next = rd64( cur + 8 );

				if ( bsz < kMinBlock || ( bsz % kAlign ) != 0 || !file.in_range( cur, bsz ) ) {
					st = Status::Corrupt;
					return 0;
				}

				if ( bsz >= total ) {
					const std::uint64_t rest = bsz - total;

					if ( rest >= kMinBlock ) {
						const std::uint64_t tail = cur + total;
						wr64( tail, rest );
						wr64( tail + 8, next );
						link_free( prev, tail );
						wr64( cur, total );
					}
					else
						link_free( prev, next );

					wr64( cur + 8, kAllocTag );
					return file.fault ? 0 : cur;
				}

				prev = cur;
				cur  = next;
			}

			st = grow_heap( total );
			if ( st != Status::Ok )
				return 0;
		}

		st = Status::NoSpace;
		return 0;
	}

	/**
	 * @brief Decode and validate a record block.
	 *
	 * Original: database_adv_to_val / database_compare_key (compared keys with
	 * strncmp across page boundaries and trusted every stored size).
	 *
	 * @return false (and sets file.fault) when the block is not a valid record.
	 */
	bool read_rec( std::uint64_t rec, Entry &e ) const noexcept {
		if ( rec < kHeaderSize || !file.in_range( rec, kBlockHeader + kRecHeader ) ) {
			file.fault = true;
			return false;
		}
		const std::uint64_t bsz = rd64( rec );
		if ( rd64( rec + 8 ) != kAllocTag || bsz < kBlockHeader + kRecHeader || !file.in_range( rec, bsz ) ) {
			file.fault = true;
			return false;
		}
		const auto kl = file.load<std::uint32_t>( rec + 16 );
		const auto vl = file.load<std::uint32_t>( rec + 20 );
		if ( kRecHeader + std::uint64_t{ kl } + vl > bsz - kBlockHeader ) {
			file.fault = true;
			return false;
		}
		e.seq   = file.load<std::uint64_t>( rec + 24 );
		e.key   = file.view( rec + 32, kl );
		e.value = file.view( rec + 32 + kl, vl );
		return !file.fault;
	}

	/**
	 * @brief Allocate and fill a record block.
	 * @return Block offset or 0 (reason in @p st).
	 */
	std::uint64_t make_record( std::string_view key, std::string_view value, std::uint64_t seq, Status &st ) noexcept {
		const std::uint64_t payload = kRecHeader + key.size() + value.size();
		const std::uint64_t rec     = alloc( payload, st );
		if ( rec == 0 )
			return 0;

		unsigned char *p = file.ptr( rec + kBlockHeader, payload );
		if ( p == nullptr ) {
			st = Status::Corrupt;
			return 0;
		}
		const auto kl = static_cast<std::uint32_t>( key.size() );
		const auto vl = static_cast<std::uint32_t>( value.size() );
		std::memcpy( p, &kl, 4 );
		std::memcpy( p + 4, &vl, 4 );
		std::memcpy( p + 8, &seq, 8 );
		if ( !key.empty() )
			std::memcpy( p + 16, key.data(), key.size() );
		if ( !value.empty() )
			std::memcpy( p + 16 + key.size(), value.data(), value.size() );
		return rec;
	}

	/**
	 * @brief Linear-probe the table for @p key.
	 *
	 * Original: database_hash_and_probe. Fixes: a tombstone never hides an
	 * existing key (the whole chain is walked before a slot is reused), the
	 * probe covers the full table instead of a single hash block, and a
	 * missing key can never be reported as a deletable slot.
	 */
	[[nodiscard]] Probe find_slot( std::string_view key, std::uint32_t h ) const noexcept {
		Probe p;
		const std::uint64_t cap = rd64( Hdr::table_cap );
		const std::uint64_t tbl = rd64( Hdr::table_off );

		if ( cap < kMinTableCap || ( cap & ( cap - 1 ) ) != 0 || cap > kMaxTableCap || !file.in_range( tbl, cap * kSlotSize ) ) {
			file.fault = true;
			return p;
		}

		std::uint64_t idx = h & ( cap - 1 );
		for ( std::uint64_t i = 0; i < cap; ++i, idx = ( idx + 1 ) & ( cap - 1 ) ) {
			const std::uint64_t sl  = tbl + idx * kSlotSize;
			const std::uint64_t rec = rd64( sl );

			if ( rec == kSlotEmpty ) {
				if ( p.ins == npos )
					p.ins = idx;
				return p;
			}
			if ( rec == kSlotTomb ) {
				if ( p.ins == npos )
					p.ins = idx;
				continue;
			}
			if ( file.load<std::uint32_t>( sl + 8 ) != h )
				continue;

			Entry e{};
			if ( !read_rec( rec, e ) )
				return p;
			if ( e.key == key ) {
				p.found = true;
				p.idx   = idx;
				return p;
			}
		}
		return p;
	}

	/**
	 * @brief Zero every slot of the table.
	 */
	void zero_table() noexcept {
		const std::uint64_t cap = rd64( Hdr::table_cap );
		unsigned char *p = file.ptr( rd64( Hdr::table_off ), cap * kSlotSize );
		if ( p != nullptr )
			std::memset( p, 0, static_cast<std::size_t>( cap * kSlotSize ) );
	}

	/**
	 * @brief Rebuild the table with @p ncap slots, dropping every tombstone.
	 *
	 * Original: database_expand. Fixes: uses stored hashes (no key re-read), the
	 * result of every re-insertion is checked, and the old table is returned to
	 * the heap only after the header points to the new one.
	 */
	Status rehash( std::uint64_t ncap ) noexcept {
		Status st = Status::Ok;
		const std::uint64_t blk = alloc( ncap * kSlotSize, st );
		if ( blk == 0 )
			return st;

		const std::uint64_t ntbl = blk + kBlockHeader;
		unsigned char *np = file.ptr( ntbl, ncap * kSlotSize );
		if ( np == nullptr )
			return Status::Corrupt;
		std::memset( np, 0, static_cast<std::size_t>( ncap * kSlotSize ) );

		const std::uint64_t otbl = rd64( Hdr::table_off );
		const std::uint64_t ocap = rd64( Hdr::table_cap );
		if ( !file.in_range( otbl, ocap * kSlotSize ) )
			return Status::Corrupt;

		for ( std::uint64_t i = 0; i < ocap; ++i ) {
			const std::uint64_t sl  = otbl + i * kSlotSize;
			const std::uint64_t rec = rd64( sl );
			if ( rec < 2 )
				continue;

			const auto hh = file.load<std::uint32_t>( sl + 8 );
			std::uint64_t idx = hh & ( ncap - 1 );
			while ( rd64( ntbl + idx * kSlotSize ) != 0 )
				idx = ( idx + 1 ) & ( ncap - 1 );

			wr64( ntbl + idx * kSlotSize, rec );
			file.store<std::uint32_t>( ntbl + idx * kSlotSize + 8, hh );
		}

		wr64( Hdr::table_off, ntbl );
		wr64( Hdr::table_cap, ncap );
		wr64( Hdr::tombs, 0 );
		free_block( otbl - kBlockHeader );
		return Status::Ok;
	}

	/**
	 * @brief Make sure one more insertion keeps the load factor <= 0.75.
	 */
	Status ensure_capacity() noexcept {
		const std::uint64_t cap   = rd64( Hdr::table_cap );
		const std::uint64_t count = rd64( Hdr::count );
		const std::uint64_t tombs = rd64( Hdr::tombs );

		if ( ( count + tombs + 1 ) * 4 <= cap * 3 )
			return Status::Ok;

		std::uint64_t ncap = cap;
		while ( ( count + 1 ) * 2 > ncap ) {
			if ( ncap >= kMaxTableCap )
				return Status::NoSpace;
			ncap <<= 1;
		}
		return rehash( ncap );
	}

	/**
	 * @brief Relink every free block in address order, merging neighbours.
	 */
	void rebuild_free_list( const std::vector<std::uint64_t> &frees ) noexcept {
		std::uint64_t head = 0;
		std::uint64_t prev = 0;
		for ( std::uint64_t off : frees ) {
			const std::uint64_t sz = rd64( off );
			if ( prev != 0 && prev + rd64( prev ) == off ) {
				wr64( prev, rd64( prev ) + sz );
				continue;
			}
			wr64( off + 8, 0 );
			if ( prev != 0 )
				wr64( prev + 8, off );
			else
				head = off;
			prev = off;
		}
		wr64( Hdr::free_head, head );
	}

	/**
	 * @brief Give the free tail of the file back to the filesystem.
	 * @return New file size, or 0 when nothing can be trimmed.
	 */
	std::uint64_t trim_tail() noexcept {
		std::uint64_t cur = rd64( Hdr::free_head );
		if ( cur == 0 )
			return 0;

		std::uint64_t before = 0;
		std::uint64_t guard  = file.size / kAlign + 2;
		while ( true ) {
			if ( guard-- == 0 || !file.in_range( cur, kBlockHeader ) )
				return 0;
			const std::uint64_t nxt = rd64( cur + 8 );
			if ( nxt == 0 )
				break;
			before = cur;
			cur    = nxt;
		}

		const std::uint64_t sz = rd64( cur );
		if ( !file.in_range( cur, sz ) || cur + sz != file.size )
			return 0;

		const std::uint64_t nsz = ( std::max )( align_up( cur, 4096 ), std::uint64_t{ 4096 } );
		if ( nsz >= file.size )
			return 0;

		const std::uint64_t rem = nsz - cur;
		if ( rem == 0 )
			link_free( before, 0 );
		else
			wr64( cur, rem );

		return nsz;
	}

	/**
	 * @brief Write a fresh, empty database into a newly created file.
	 */
	Status format() noexcept {
		unsigned char *h = file.ptr( 0, kHeaderSize );
		if ( h == nullptr )
			return Status::Corrupt;

		std::memset( h, 0, static_cast<std::size_t>( kHeaderSize ) );
		std::memcpy( h + Hdr::magic, kMagic, sizeof( kMagic ) );
		file.store<std::uint32_t>( Hdr::version, kVersion );
		file.store<std::uint32_t>( Hdr::header_size, static_cast<std::uint32_t>( kHeaderSize ) );
		wr64( Hdr::next_seq, 1 );

		// The whole heap starts as one free block.
		wr64( kHeaderSize, file.size - kHeaderSize );
		wr64( kHeaderSize + 8, 0 );
		wr64( Hdr::free_head, kHeaderSize );

		// Initial table.
		Status st = Status::Ok;
		const std::uint64_t blk = alloc( kMinTableCap * kSlotSize, st );
		if ( blk == 0 )
			return st;

		wr64( Hdr::table_off, blk + kBlockHeader );
		wr64( Hdr::table_cap, kMinTableCap );
		zero_table();

		return check( Status::Ok );
	}

	/**
	 * @brief Cheap structural validation of an existing header.
	 *
	 * Original: _has_magic_seq only compared 4 bytes and silently re-initialised
	 * (destroying) any file that did not match.
	 */
	[[nodiscard]] Status validate_header() const noexcept {
		if ( file.size < kHeaderSize + kMinBlock )
			return Status::BadFormat;
		if ( std::memcmp( file.base + Hdr::magic, kMagic, sizeof( kMagic ) ) != 0 )
			return Status::BadFormat;
		if ( file.load<std::uint32_t>( Hdr::version ) != kVersion
			|| file.load<std::uint32_t>( Hdr::header_size ) != kHeaderSize )
			return Status::BadFormat;
		if ( ( file.size % kAlign ) != 0 )
			return Status::Corrupt;

		const std::uint64_t cap  = rd64( Hdr::table_cap );
		const std::uint64_t tbl  = rd64( Hdr::table_off );
		const std::uint64_t head = rd64( Hdr::free_head );

		if ( cap < kMinTableCap || cap > kMaxTableCap || ( cap & ( cap - 1 ) ) != 0 )
			return Status::Corrupt;
		if ( tbl < kHeaderSize + kBlockHeader || !file.in_range( tbl, cap * kSlotSize ) )
			return Status::Corrupt;
		if ( head != 0 && ( head < kHeaderSize || head >= file.size || ( head % kAlign ) != 0 ) )
			return Status::Corrupt;

		return check( Status::Ok );
	}



	/* ---------------------------------------------------------------------- */
	/*  Public API                                                            */
	/* ---------------------------------------------------------------------- */

	/** @return true when the database is open. */
	[[nodiscard]] bool is_open() const noexcept { return file.is_open(); }

	/** @return Path given to open(). */
	[[nodiscard]] const std::filesystem::path &path() const noexcept { return file.path; }

	/**
	 * @brief Open (and create when allowed) a database file.
	 *
	 * Original: database_open / dbfile_open / database_init. Fixes: files that
	 * are not KamooDB files are rejected instead of being overwritten, the
	 * header page size can no longer disagree with the mapping, and an unclean
	 * shutdown triggers verify(true).
	 *
	 * @param p File path (parent directory must exist).
	 * @param o Options.
	 * @return Ok, NotFound, Locked, BadFormat, Corrupt, IoError or NoSpace.
	 */
	Status open( const std::filesystem::path &p, const Options &o = Options{} ) {
		close();
		opts = o;

		bool created = false;
		Status s = file.open( p, o, created );
		if ( s != Status::Ok )
			return s;

		s = created ? format() : validate_header();
		if ( s != Status::Ok ) {
			file.close();
			return s;
		}

		if ( !created ) {
			const bool dirty = ( file.load<std::uint32_t>( Hdr::flags ) & kFlagDirty ) != 0;
			if ( dirty || o.verify ) {
				const VerifyReport r = verify( true );
				if ( r.status != Status::Ok ) {
					file.close();
					return r.status;
				}
			}
		}

		file.store<std::uint32_t>( Hdr::flags, file.load<std::uint32_t>( Hdr::flags ) | kFlagDirty );
		s = done( Status::Ok, false );
		if ( s == Status::Ok )
			s = file.flush( true );
		if ( s != Status::Ok )
			file.close();
		return s;
	}

	/**
	 * @brief Clear the dirty flag, optionally trim the file, flush and close.
	 *
	 * Original: database_close (leaked the page array, unmapped pages that were
	 * never mapped, never flushed).
	 */
	Status close() noexcept {
		if ( file.is_open() ) {
			std::uint64_t trunc = 0;
			if ( !file.fault ) {
				if ( opts.trim_on_close )
					trunc = trim_tail();
				file.store<std::uint32_t>( Hdr::flags, file.load<std::uint32_t>( Hdr::flags ) & ~kFlagDirty );
			}
			file.close( trunc );
		}
		file.fault = false;
		iterating  = 0;
		return Status::Ok;
	}

	/**
	 * @brief Close and delete the file.
	 *
	 * Original: database_close_and_remove.
	 */
	Status remove_file() {
		const std::filesystem::path p = file.path;
		close();
		std::error_code ec;
		std::filesystem::remove( p, ec );
		return ec ? Status::IoError : Status::Ok;
	}

	/**
	 * @brief Flush the mapped view to disk.
	 */
	Status flush() noexcept { return file.flush( true ); }

	/**
	 * @brief Insert or replace a value.
	 *
	 * Original: database_put. Fixes: the item counter only grows on a real
	 * insertion, an existing key is always found before a tombstone is reused,
	 * a full block no longer leaks the storage just written, and keys and
	 * values are length-prefixed (NUL safe).
	 *
	 * @param key   Non-empty key, at most kMaxKeyLen bytes.
	 * @param value Value, at most kMaxValueLen bytes (may be empty).
	 * @return Ok, InvalidArg, Busy, NoSpace, Corrupt or NotOpen.
	 *
	 * @warning key/value must not point into the mapped file.
	 */
	Status put( std::string_view key, std::string_view value ) {
		if ( !file.is_open() )
			return Status::NotOpen;
		if ( iterating != 0 )
			return Status::Busy;
		if ( key.empty() || key.size() > kMaxKeyLen || value.size() > kMaxValueLen )
			return Status::InvalidArg;

		Status s = ensure_capacity();
		if ( s != Status::Ok )
			return done( s, true );

		const std::uint32_t h = hash_bytes( key );
		const Probe p = find_slot( key, h );
		if ( file.fault )
			return done( Status::Ok, false );
		if ( !p.found && p.ins == npos ) {
			file.fault = true;
			return done( Status::Ok, false );
		}

		const std::uint64_t tbl = rd64( Hdr::table_off );
		std::uint64_t seq = 0;
		std::uint64_t old = 0;

		if ( p.found ) {
			old = rd64( tbl + p.idx * kSlotSize );
			Entry e{};
			if ( !read_rec( old, e ) )
				return done( Status::Ok, false );
			seq = e.seq;
		}
		else
			seq = rd64( Hdr::next_seq );

		const std::uint64_t rec = make_record( key, value, seq, s );
		if ( rec == 0 )
			return done( s, true );

		if ( p.found ) {
			wr64( tbl + p.idx * kSlotSize, rec );
			free_block( old );
		}
		else {
			const std::uint64_t sl = tbl + p.ins * kSlotSize;
			const bool was_tomb = rd64( sl ) == kSlotTomb;
			wr64( sl, rec );
			file.store<std::uint32_t>( sl + 8, h );
			wr64( Hdr::count, rd64( Hdr::count ) + 1 );
			if ( was_tomb )
				wr64( Hdr::tombs, rd64( Hdr::tombs ) - 1 );
			wr64( Hdr::next_seq, seq + 1 );
		}
		return done( Status::Ok, true );
	}

	/**
	 * @brief Read a value into @p out.
	 *
	 * Original: database_get (returned a malloc'ed pointer, searched only the
	 * first hash block).
	 *
	 * @return Ok, NotFound, Corrupt or NotOpen.
	 */
	Status read( std::string_view key, std::string &out ) const {
		if ( !file.is_open() )
			return Status::NotOpen;
		if ( key.empty() || key.size() > kMaxKeyLen )
			return Status::NotFound;

		const Probe p = find_slot( key, hash_bytes( key ) );
		if ( !p.found )
			return check( Status::NotFound );

		Entry e{};
		if ( !read_rec( rd64( rd64( Hdr::table_off ) + p.idx * kSlotSize ), e ) )
			return check( Status::Ok );

		out.assign( e.value.data(), e.value.size() );
		return check( Status::Ok );
	}

	/**
	 * @brief Read a value, std::nullopt when missing or on error.
	 */
	[[nodiscard]] std::optional<std::string> get( std::string_view key ) const {
		std::string out;
		if ( read( key, out ) != Status::Ok )
			return std::nullopt;
		return out;
	}

	/**
	 * @brief Check whether a key exists.
	 */
	[[nodiscard]] bool has( std::string_view key ) const {
		if ( !file.is_open() || key.empty() || key.size() > kMaxKeyLen )
			return false;
		const Probe p = find_slot( key, hash_bytes( key ) );
		return check( Status::Ok ) == Status::Ok && p.found;
	}

	/**
	 * @brief Delete a key.
	 *
	 * Original: database_del. Fixes: deleting a missing key no longer marks an
	 * empty slot as deleted and no longer decrements the item counter.
	 *
	 * @return Ok, NotFound, InvalidArg, Busy, Corrupt or NotOpen.
	 */
	Status del( std::string_view key ) {
		if ( !file.is_open() )
			return Status::NotOpen;
		if ( iterating != 0 )
			return Status::Busy;
		if ( key.empty() || key.size() > kMaxKeyLen )
			return Status::InvalidArg;

		const Probe p = find_slot( key, hash_bytes( key ) );
		if ( file.fault )
			return done( Status::Ok, false );
		if ( !p.found )
			return Status::NotFound;

		const std::uint64_t sl  = rd64( Hdr::table_off ) + p.idx * kSlotSize;
		const std::uint64_t rec = rd64( sl );

		wr64( sl, kSlotTomb );
		file.store<std::uint32_t>( sl + 8, 0 );
		free_block( rec );

		const std::uint64_t count = rd64( Hdr::count );
		wr64( Hdr::count, count > 0 ? count - 1 : 0 );
		wr64( Hdr::tombs, rd64( Hdr::tombs ) + 1 );

		if ( count <= 1 ) {
			zero_table();
			wr64( Hdr::tombs, 0 );
		}
		return done( Status::Ok, true );
	}

	/**
	 * @brief Delete every item.
	 */
	Status clear() {
		if ( !file.is_open() )
			return Status::NotOpen;
		if ( iterating != 0 )
			return Status::Busy;

		const std::uint64_t cap = rd64( Hdr::table_cap );
		const std::uint64_t tbl = rd64( Hdr::table_off );
		if ( !file.in_range( tbl, cap * kSlotSize ) ) {
			file.fault = true;
			return done( Status::Ok, false );
		}
		for ( std::uint64_t i = 0; i < cap; ++i ) {
			const std::uint64_t rec = rd64( tbl + i * kSlotSize );
			if ( rec >= 2 )
				free_block( rec );
		}
		zero_table();
		wr64( Hdr::count, 0 );
		wr64( Hdr::tombs, 0 );

		// Shrink the table back to its minimum so the file can be trimmed on close.
		Status s = Status::Ok;
		if ( cap > kMinTableCap )
			s = rehash( kMinTableCap );
		return done( s, true );
	}

	/**
	 * @brief Visit every item (table order, NOT insertion order; use Entry::seq to sort).
	 *
	 * The callback may return bool (false stops the walk) or void. Mutating the
	 * database from inside the callback returns Status::Busy. Entry views are
	 * only valid inside the callback.
	 *
	 * @return Ok, Corrupt or NotOpen.
	 */
	template <class F>
	Status for_each( F &&fn ) const {
		if ( !file.is_open() )
			return Status::NotOpen;

		const IterGuard guard( *this );
		const std::uint64_t cap = rd64( Hdr::table_cap );
		const std::uint64_t tbl = rd64( Hdr::table_off );
		if ( !file.in_range( tbl, cap * kSlotSize ) ) {
			file.fault = true;
			return check( Status::Ok );
		}

		for ( std::uint64_t i = 0; i < cap; ++i ) {
			const std::uint64_t rec = rd64( tbl + i * kSlotSize );
			if ( rec < 2 )
				continue;

			Entry e{};
			if ( !read_rec( rec, e ) )
				break;

			if constexpr ( std::is_convertible_v<std::invoke_result_t<F &, const Entry &>, bool> ) {
				if ( !fn( e ) )
					break;
			}
			else
				fn( e );
		}
		return check( Status::Ok );
	}

	/** @return Number of live items (0 when closed). */
	[[nodiscard]] std::uint64_t count() const noexcept {
		return file.is_open() ? rd64( Hdr::count ) : 0;
	}

	/**
	 * @brief Snapshot of internal counters.
	 */
	[[nodiscard]] Stats stats() const noexcept {
		Stats s{};
		if ( !file.is_open() )
			return s;

		s.count          = rd64( Hdr::count );
		s.tombstones     = rd64( Hdr::tombs );
		s.table_capacity = rd64( Hdr::table_cap );
		s.file_size      = file.size;

		std::uint64_t cur   = rd64( Hdr::free_head );
		std::uint64_t guard = file.size / kAlign + 2;
		while ( cur != 0 && guard-- != 0 && file.in_range( cur, kBlockHeader ) ) {
			s.free_bytes += rd64( cur );
			cur = rd64( cur + 8 );
		}
		file.fault = false;
		return s;
	}

	/**
	 * @brief Walk the whole file and validate it.
	 *
	 * Checks the block chain, the free list, every slot (record bounds, stored
	 * hash, probe reachability), the counters and orphaned blocks.
	 * With @p repair, counters are recomputed, the free list is rebuilt from the
	 * block chain and orphaned blocks (left by an interrupted put/del) are freed.
	 * A broken block chain or table is never repairable: Status::Corrupt.
	 *
	 * @param repair Fix what can be fixed.
	 */
	VerifyReport verify( bool repair ) {
		VerifyReport r;
		if ( !file.is_open() ) {
			r.status = Status::NotOpen;
			return r;
		}
		file.fault = false;

		const auto corrupt = [&]() -> VerifyReport {
			r.status   = Status::Corrupt;
			file.fault = false;
			return r;
		};

		// 1. Walk the block chain.
		std::vector<std::uint64_t> allocs;
		std::vector<std::uint64_t> frees;

		std::uint64_t off = kHeaderSize;
		while ( off < file.size ) {
			if ( !file.in_range( off, kBlockHeader ) )
				return corrupt();
			const std::uint64_t bsz = rd64( off );
			if ( bsz < kMinBlock || ( bsz % kAlign ) != 0 || bsz > file.size - off )
				return corrupt();
			( rd64( off + 8 ) == kAllocTag ? allocs : frees ).push_back( off );
			off += bsz;
		}
		if ( off != file.size )
			return corrupt();

		r.blocks      = allocs.size() + frees.size();
		r.free_blocks = frees.size();

		// 2. Free list must list exactly the free blocks, in address order.
		{
			bool match = true;
			std::uint64_t cur = rd64( Hdr::free_head );
			std::size_t   i   = 0;
			while ( cur != 0 ) {
				if ( i >= frees.size() || frees[i] != cur ) {
					match = false;
					break;
				}
				cur = rd64( cur + 8 );
				++i;
			}
			if ( match && i != frees.size() )
				match = false;

			if ( !match ) {
				if ( !repair )
					return corrupt();
				rebuild_free_list( frees );
				r.repaired = true;
			}
		}

		// 3. Table.
		const std::uint64_t cap  = rd64( Hdr::table_cap );
		const std::uint64_t tbl  = rd64( Hdr::table_off );
		if ( cap < kMinTableCap || cap > kMaxTableCap || ( cap & ( cap - 1 ) ) != 0 || tbl < kHeaderSize + kBlockHeader )
			return corrupt();

		const auto find_alloc = [&]( std::uint64_t o ) -> std::size_t {
			const auto it = std::lower_bound( allocs.begin(), allocs.end(), o );
			if ( it == allocs.end() || *it != o )
				return static_cast<std::size_t>( -1 );
			return static_cast<std::size_t>( it - allocs.begin() );
		};

		const std::uint64_t tblk = tbl - kBlockHeader;
		const std::size_t   ti   = find_alloc( tblk );
		if ( ti == static_cast<std::size_t>( -1 ) || rd64( tblk ) < cap * kSlotSize + kBlockHeader )
			return corrupt();

		std::vector<char> used( allocs.size(), 0 );
		used[ti] = 1;

		std::uint64_t live = 0, tombs = 0, max_seq = 0;
		for ( std::uint64_t idx = 0; idx < cap; ++idx ) {
			const std::uint64_t sl  = tbl + idx * kSlotSize;
			const std::uint64_t rec = rd64( sl );
			if ( rec == kSlotEmpty )
				continue;
			if ( rec == kSlotTomb ) {
				++tombs;
				continue;
			}

			const std::size_t ri = find_alloc( rec );
			if ( ri == static_cast<std::size_t>( -1 ) || used[ri] )
				return corrupt();
			used[ri] = 1;

			Entry e{};
			if ( !read_rec( rec, e ) || e.key.empty() )
				return corrupt();

			const std::uint32_t h = hash_bytes( e.key );
			if ( h != file.load<std::uint32_t>( sl + 8 ) )
				return corrupt();

			const Probe pr = find_slot( e.key, h );
			if ( !pr.found || pr.idx != idx )
				return corrupt();

			max_seq = ( std::max )( max_seq, e.seq );
			++live;
		}
		if ( file.fault )
			return corrupt();

		// 4. Counters.
		if ( live != rd64( Hdr::count ) || tombs != rd64( Hdr::tombs ) ) {
			if ( !repair )
				return corrupt();
			wr64( Hdr::count, live );
			wr64( Hdr::tombs, tombs );
			r.repaired = true;
		}
		if ( max_seq >= rd64( Hdr::next_seq ) ) {
			if ( !repair )
				return corrupt();
			wr64( Hdr::next_seq, max_seq + 1 );
			r.repaired = true;
		}

		// 5. Orphans.
		for ( std::size_t i = 0; i < allocs.size(); ++i )
			if ( !used[i] )
				++r.orphans;

		if ( repair && r.orphans != 0 ) {
			for ( std::size_t i = 0; i < allocs.size(); ++i ) {
				if ( !used[i] ) {
					free_block( allocs[i] );
					++r.reclaimed;
				}
			}
			r.repaired = true;
		}

		r.live       = live;
		r.tombstones = tombs;
		if ( file.fault )
			return corrupt();
		return r;
	}
};

} // namespace kamoodb
