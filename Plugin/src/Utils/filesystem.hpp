/**
 * @file filesystem.hpp
 * @license GPL v2.0 License
 */



#pragma once

#include <Windows.h>
#include <string>

namespace fs {

	/**
	 * @brief Check if file exists on filesystem.
	 *
	 * Helper function based on Win32 API. Returns false if path
	 * doesn't exist or represents a directory.
	 *
	 * @param path Absolute file path in UTF-16.
	 * @return true if file exists and is not a directory.
	 * @return false otherwise.
	 *
	 * @example
	 * @code{.cpp}
	 * if (fs::fileExists(L"C:\\file.txt")) {
	 *     // File exists
	 * }
	 * @endcode
	 */
	inline bool fileExists( const std::wstring &path ) {
		DWORD attrib = GetFileAttributesW( path.c_str() );
		return ( attrib != INVALID_FILE_ATTRIBUTES && !( attrib & FILE_ATTRIBUTE_DIRECTORY ) );
	}



	/**
	 * @brief Save binary data to file
	 * @param filePath Target file path (UTF-16)
	 * @param data Binary data to save
	 * @param size Size of data in bytes
	 * @return true on success, false on error
	 */
	inline bool SaveToFile( const std::wstring &filePath, const BYTE *data, size_t size ) {
		if ( filePath.empty() || !data || size == 0 )
			return false;

		HANDLE hFile = CreateFileW( filePath.c_str(), GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL );

		if ( hFile == INVALID_HANDLE_VALUE )
			return false;

		DWORD bytesWritten = 0;
		BOOL success = WriteFile( hFile, data, static_cast<DWORD>( size ), &bytesWritten, NULL );

		CloseHandle( hFile );

		return ( success && bytesWritten == size );
	}



	/**
	 * @brief Prefix a path with `\\?\` when it is too long for the classic API.
	 *
	 * Short paths are returned unchanged. Long ones are made absolute first.
	 *
	 * @param path File or directory path (UTF-16).
	 * @return Path usable by the wide Windows and C runtime functions.
	 */
	inline std::wstring extendedPath( const std::wstring &path ) {
		// 248 is the classic limit for directories (MAX_PATH - 12).
		if ( path.size() < 248 || path.starts_with( L"\\\\?\\" ) )
			return path;

		const DWORD size = GetFullPathNameW( path.c_str(), 0, nullptr, nullptr );
		if ( size == 0 )
			return path;

		std::wstring full( size, L'\0' );
		full.resize( GetFullPathNameW( path.c_str(), size, full.data(), nullptr ) );

		if ( full.starts_with( L"\\\\" ) )
			return L"\\\\?\\UNC\\" + full.substr( 2 );

		return L"\\\\?\\" + full;
	}



	/**
	 * @brief Create a directory and every missing parent.
	 *
	 * @param path Directory path (UTF-16), without a trailing slash.
	 * @return true if the directory exists at the end. On failure the reason is
	 *         in GetLastError().
	 */
	inline bool CreateDirectoryTree( const std::wstring &path ) {
		const DWORD attrs = GetFileAttributesW( path.c_str() );

		if ( attrs != INVALID_FILE_ATTRIBUTES ) {
			if ( attrs & FILE_ATTRIBUTE_DIRECTORY )
				return true;

			SetLastError( ERROR_ALREADY_EXISTS );
			return false;
		}

		const size_t slash = path.find_last_of( L"\\/" );

		// A parent ending in ':' is a drive, which is never created.
		if ( slash != std::wstring::npos && slash > 0 && path[slash - 1] != L':' ) {
			if ( !CreateDirectoryTree( path.substr( 0, slash ) ) )
				return false;
		}

		return CreateDirectoryW( path.c_str(), nullptr ) || GetLastError() == ERROR_ALREADY_EXISTS;
	}



	/**
	 * @brief Create the parent directories of a file path.
	 * @param path File path (UTF-16). The last component is not created.
	 * @return true on success, false on error
	 */
	inline bool CreateDirectoriesRecursive( const std::wstring &path ) {
		if ( path.empty() )
			return false;

		// Extract directory from full path
		const size_t lastSlash = path.find_last_of( L"\\/" );
		if ( lastSlash == std::wstring::npos )
			return true; // No directory to create

		const std::wstring dirPath = path.substr( 0, lastSlash );
		if ( dirPath.empty() || dirPath.back() == L':' )
			return true;

		return CreateDirectoryTree( dirPath );
	}



	/**
	* @brief Reads a text file into a UTF-8 string.
	*
	* Handles UTF-8 BOM stripping automatically.
	* Rejects files larger than 10 MB as a safety guard.
	*
	* @param path  Absolute file path (UTF-16).
	* @param out   Output string in UTF-8.
	* @return true on success, false on error.
	*/
	inline bool ReadTextFile( const std::wstring &path, std::string &out ) {
		// clang-format off
		HANDLE hFile = CreateFileW(
			path.c_str(),
			GENERIC_READ,
			FILE_SHARE_READ,
			nullptr,
			OPEN_EXISTING,
			FILE_ATTRIBUTE_NORMAL,
			nullptr
		);
		// clang-format on

		if ( hFile == INVALID_HANDLE_VALUE )
			return false;

		LARGE_INTEGER size;
		if ( !GetFileSizeEx( hFile, &size ) || size.QuadPart > 10 * 1024 * 1024 ) {
			CloseHandle( hFile );
			return false;
		}

		out.resize( static_cast<size_t>( size.QuadPart ) );
		DWORD bytesRead = 0;

		// clang-format off
		BOOL ok = ::ReadFile(
			hFile, out.data(),
			static_cast<DWORD>( size.QuadPart ),
			&bytesRead, nullptr
		);
		// clang-format on

		CloseHandle( hFile );

		if ( !ok || bytesRead != static_cast<DWORD>( size.QuadPart ) ) {
			out.clear();
			return false;
		}

		// Strip UTF-8 BOM if present
		// clang-format off
		if ( out.size() >= 3
		&& (unsigned char)out[0] == 0xEF
		&& (unsigned char)out[1] == 0xBB
		&& (unsigned char)out[2] == 0xBF )
			out.erase( 0, 3 );
		// clang-format on

		return true;
	}
} // namespace fs
