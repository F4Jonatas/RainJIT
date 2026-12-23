/**
 * @file lfs.cpp
 * @brief Implementation of the native `lfs` module (see lfs.hpp).
 * @license GPL v2.0 License
 *
 * Arguments are checked before any C++ object is created, so a Lua error never
 * jumps over a destructor.
 */

#include "lfs.hpp"
#include "lfs_icon.hpp"
#include "lfs_stats.hpp"

#include <Utils/filesystem.hpp>
#include <Utils/strings.hpp>

#include <ShlObj.h>

#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <direct.h>
#include <fcntl.h>
#include <io.h>
#include <sys/locking.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/utime.h>

#pragma comment( lib, "shell32.lib" )
#pragma comment( lib, "ole32.lib" )

#ifndef SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE
#define SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE 0x2
#endif


namespace lfs {
	namespace {

		constexpr const char *DIR_METATABLE = "rainjit.lfs.dir";
		constexpr const char *LOCK_METATABLE = "rainjit.lfs.lock";

		/// Directory iterator state. Trivially destructible.
		struct DirData {
			HANDLE handle;
			DWORD openError;
			bool pending; ///< `data` holds an entry not returned yet.
			bool closed;
			WIN32_FIND_DATAW data;
		};

		/// Directory lock state.
		struct LockData {
			HANDLE handle;
		};



		// ---------------------------------------------------------------------
		// Helpers
		// ---------------------------------------------------------------------

		/// UTF-8 Lua string to a UTF-16 path, safe for long paths.
		std::wstring toPath( const char *utf8 ) {
			return fs::extendedPath( utf8_to_wstring( utf8 ) );
		}


		void pushWide( lua_State *L, const std::wstring &text ) {
			const std::string utf8 = wstring_to_utf8( text );
			lua_pushlstring( L, utf8.c_str(), utf8.size() );
		}


		/// Push the text of a C runtime error.
		void pushErrnoText( lua_State *L, int code ) {
			char buffer[256] = {};
			strerror_s( buffer, sizeof( buffer ), code );
			lua_pushstring( L, buffer );
		}


		/// nil, message, errno (same shape as LuaFileSystem).
		int pushError( lua_State *L, const char *info ) {
			const int code = errno;
			lua_pushnil( L );
			pushErrnoText( L, code );

			if ( info ) {
				lua_pushfstring( L, "%s: %s", info, lua_tostring( L, -1 ) );
				lua_remove( L, -2 );
			}

			lua_pushinteger( L, code );
			return 3;
		}


		int pushResult( lua_State *L, int result ) {
			if ( result == -1 )
				return pushError( L, nullptr );

			lua_pushboolean( L, 1 );
			return 1;
		}


		/// nil, message for a failed Windows API call.
		int pushWinError( lua_State *L, const char *info, DWORD code = GetLastError() ) {
			wchar_t *buffer = nullptr;

			// clang-format off
			FormatMessageW(
				FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS,
				nullptr, code, 0, reinterpret_cast<LPWSTR>( &buffer ), 0, nullptr
			);
			// clang-format on

			std::wstring message = buffer ? trimW( buffer ) : L"Unknown error";

			if ( buffer )
				LocalFree( buffer );

			lua_pushnil( L );
			pushWide( L, message );

			if ( info ) {
				lua_pushfstring( L, "%s: %s", info, lua_tostring( L, -1 ) );
				lua_remove( L, -2 );
			}

			return 2;
		}



		// ---------------------------------------------------------------------
		// Attributes
		// ---------------------------------------------------------------------

		const char *modeName( unsigned short mode ) {
			if ( mode & _S_IFREG )
				return "file";
			if ( mode & _S_IFDIR )
				return "directory";
			if ( mode & _S_IFCHR )
				return "char device";
			if ( mode & _S_IFIFO )
				return "named pipe";
			return "other";
		}


		struct Stat {
			struct _stat64 info;
			bool link; ///< Junction or symbolic link (symlinkattributes only).
		};


		void pushPermissions( lua_State *L, unsigned short mode ) {
			char text[10] = "---------";

			for ( int group = 0; group < 3; ++group ) {
				if ( mode & _S_IREAD )
					text[group * 3] = 'r';
				if ( mode & _S_IWRITE )
					text[group * 3 + 1] = 'w';
				if ( mode & _S_IEXEC )
					text[group * 3 + 2] = 'x';
			}

			lua_pushlstring( L, text, 9 );
		}


		const char *const ATTRIBUTE_NAMES[] = { "mode", "dev", "ino", "nlink", "uid", "gid", "rdev", "access", "modification", "change", "size", "permissions", nullptr };


		/// Numbers are pushed as doubles so sizes above 2 GB survive on x86.
		void pushAttribute( lua_State *L, const Stat &stat, int index ) {
			const struct _stat64 &s = stat.info;

			switch ( index ) {
				case 0: lua_pushstring( L, stat.link ? "link" : modeName( s.st_mode ) ); break;
				case 1: lua_pushnumber( L, s.st_dev ); break;
				case 2: lua_pushnumber( L, s.st_ino ); break;
				case 3: lua_pushnumber( L, s.st_nlink ); break;
				case 4: lua_pushnumber( L, s.st_uid ); break;
				case 5: lua_pushnumber( L, s.st_gid ); break;
				case 6: lua_pushnumber( L, s.st_rdev ); break;
				case 7: lua_pushnumber( L, static_cast<lua_Number>( s.st_atime ) ); break;
				case 8: lua_pushnumber( L, static_cast<lua_Number>( s.st_mtime ) ); break;
				case 9: lua_pushnumber( L, static_cast<lua_Number>( s.st_ctime ) ); break;
				case 10: lua_pushnumber( L, static_cast<lua_Number>( s.st_size ) ); break;
				default: pushPermissions( L, s.st_mode ); break;
			}
		}


		__time64_t toUnixTime( const FILETIME &time ) {
			ULARGE_INTEGER value;
			value.LowPart = time.dwLowDateTime;
			value.HighPart = time.dwHighDateTime;
			return static_cast<__time64_t>( value.QuadPart / 10000000ULL - 11644473600ULL );
		}


		/// Stat that reports junctions and symbolic links instead of following them.
		bool linkStat( const std::wstring &path, Stat &stat ) {
			WIN32_FILE_ATTRIBUTE_DATA data;

			if ( !GetFileAttributesExW( path.c_str(), GetFileExInfoStandard, &data ) ) {
				_set_errno( ENOENT );
				return false;
			}

			if ( data.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT ) {
				std::wstring name = path;
				while ( !name.empty() && ( name.back() == L'\\' || name.back() == L'/' ) )
					name.pop_back();

				WIN32_FIND_DATAW find;
				const HANDLE handle = FindFirstFileW( name.c_str(), &find );

				if ( handle != INVALID_HANDLE_VALUE ) {
					FindClose( handle );

					// Other reparse points (cloud files, for example) are not links.
					if ( IsReparseTagNameSurrogate( find.dwReserved0 ) ) {
						stat.info = {};
						stat.info.st_atime = toUnixTime( data.ftLastAccessTime );
						stat.info.st_mtime = toUnixTime( data.ftLastWriteTime );
						stat.info.st_ctime = toUnixTime( data.ftCreationTime );
						stat.link = true;
						return true;
					}
				}
			}

			return _wstat64( path.c_str(), &stat.info ) == 0;
		}


		/// Final path of the file a link points to.
		bool linkTarget( const std::wstring &path, std::wstring &target ) {
			// clang-format off
			const HANDLE handle = CreateFileW(
				path.c_str(), 0, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
				nullptr, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, nullptr
			);
			// clang-format on

			if ( handle == INVALID_HANDLE_VALUE )
				return false;

			std::wstring buffer( 32768, L'\0' );
			const DWORD length = GetFinalPathNameByHandleW( handle, buffer.data(), static_cast<DWORD>( buffer.size() ), FILE_NAME_NORMALIZED );
			const DWORD error = GetLastError();
			CloseHandle( handle );

			if ( length == 0 || length >= buffer.size() ) {
				SetLastError( error );
				return false;
			}

			buffer.resize( length );

			if ( buffer.starts_with( L"\\\\?\\UNC\\" ) )
				buffer.replace( 0, 8, L"\\\\" );
			else if ( buffer.starts_with( L"\\\\?\\" ) )
				buffer.erase( 0, 4 );

			target = std::move( buffer );
			return true;
		}


		/// Shared by attributes() and symlinkattributes().
		int fileInfo( lua_State *L, bool followLinks ) {
			const char *file = luaL_checkstring( L, 1 );
			const char *member = lua_isstring( L, 2 ) ? lua_tostring( L, 2 ) : nullptr;
			const bool wantsTarget = !followLinks && member && std::strcmp( member, "target" ) == 0;

			int index = -1;

			if ( member && !wantsTarget ) {
				for ( int i = 0; ATTRIBUTE_NAMES[i]; ++i ) {
					if ( std::strcmp( ATTRIBUTE_NAMES[i], member ) == 0 )
						index = i;
				}

				if ( index < 0 )
					return luaL_error( L, "invalid attribute name '%s'", member );
			}

			const std::wstring path = toPath( file );

			if ( wantsTarget ) {
				std::wstring target;

				if ( !linkTarget( path, target ) )
					return pushWinError( L, "could not obtain link target" );

				pushWide( L, target );
				return 1;
			}

			Stat stat{};
			const bool found = followLinks ? _wstat64( path.c_str(), &stat.info ) == 0 : linkStat( path, stat );

			if ( !found ) {
				const int code = errno;
				lua_pushnil( L );
				pushErrnoText( L, code );
				lua_pushfstring( L, "cannot obtain information from file '%s': %s", file, lua_tostring( L, -1 ) );
				lua_remove( L, -2 );
				lua_pushinteger( L, code );
				return 3;
			}

			if ( index >= 0 ) {
				pushAttribute( L, stat, index );
				return 1;
			}

			lua_settop( L, 2 );

			if ( !lua_istable( L, 2 ) )
				lua_newtable( L );

			for ( int i = 0; ATTRIBUTE_NAMES[i]; ++i ) {
				pushAttribute( L, stat, i );
				lua_setfield( L, -2, ATTRIBUTE_NAMES[i] );
			}

			std::wstring target;

			if ( !followLinks && linkTarget( path, target ) ) {
				pushWide( L, target );
				lua_setfield( L, -2, "target" );
			}

			return 1;
		}


		int attributes( lua_State *L ) {
			return fileInfo( L, true );
		}


		int symlinkAttributes( lua_State *L ) {
			return fileInfo( L, false );
		}


		int touch( lua_State *L ) {
			const char *file = luaL_checkstring( L, 1 );
			struct __utimbuf64 times{};
			const bool now = lua_gettop( L ) == 1;

			if ( !now ) {
				times.actime = static_cast<__time64_t>( luaL_optnumber( L, 2, 0 ) );
				times.modtime = static_cast<__time64_t>( luaL_optnumber( L, 3, static_cast<lua_Number>( times.actime ) ) );
			}

			return pushResult( L, _wutime64( toPath( file ).c_str(), now ? nullptr : &times ) );
		}



		// ---------------------------------------------------------------------
		// Directories and links
		// ---------------------------------------------------------------------

		int changeDir( lua_State *L ) {
			const char *path = luaL_checkstring( L, 1 );

			if ( _wchdir( toPath( path ).c_str() ) != 0 ) {
				const int code = errno;
				lua_pushnil( L );
				pushErrnoText( L, code );
				lua_pushfstring( L, "Unable to change working directory to '%s'\n%s\n", path, lua_tostring( L, -1 ) );
				lua_remove( L, -2 );
				return 2;
			}

			lua_pushboolean( L, 1 );
			return 1;
		}


		int currentDir( lua_State *L ) {
			wchar_t *path = _wgetcwd( nullptr, 0 );

			if ( !path )
				return pushError( L, "get_dir getcwd() failed" );

			pushWide( L, path );
			std::free( path );
			return 1;
		}


		int makeDir( lua_State *L ) {
			const char *path = luaL_checkstring( L, 1 );
			return pushResult( L, _wmkdir( toPath( path ).c_str() ) );
		}


		int removeDir( lua_State *L ) {
			const char *path = luaL_checkstring( L, 1 );
			return pushResult( L, _wrmdir( toPath( path ).c_str() ) );
		}


		void closeDir( DirData *dir ) {
			if ( !dir->closed && dir->handle != INVALID_HANDLE_VALUE )
				FindClose( dir->handle );

			dir->handle = INVALID_HANDLE_VALUE;
			dir->closed = true;
		}


		int dirNext( lua_State *L ) {
			auto *dir = static_cast<DirData *>( luaL_checkudata( L, 1, DIR_METATABLE ) );
			luaL_argcheck( L, !dir->closed, 1, "closed directory" );

			if ( dir->openError != ERROR_SUCCESS ) {
				dir->closed = true;
				return pushWinError( L, nullptr, dir->openError );
			}

			if ( !dir->pending && !FindNextFileW( dir->handle, &dir->data ) ) {
				closeDir( dir );
				return 0;
			}

			dir->pending = false;
			pushWide( L, dir->data.cFileName );
			return 1;
		}


		int dirClose( lua_State *L ) {
			closeDir( static_cast<DirData *>( luaL_checkudata( L, 1, DIR_METATABLE ) ) );
			return 0;
		}


		int dirIterator( lua_State *L ) {
			const char *path = luaL_checkstring( L, 1 );

			lua_pushcfunction( L, dirNext );

			auto *dir = static_cast<DirData *>( lua_newuserdata( L, sizeof( DirData ) ) );
			dir->handle = INVALID_HANDLE_VALUE;
			dir->openError = ERROR_SUCCESS;
			dir->pending = false;
			dir->closed = false;
			luaL_getmetatable( L, DIR_METATABLE );
			lua_setmetatable( L, -2 );

			std::wstring pattern = utf8_to_wstring( path );

			if ( pattern.empty() || ( pattern.back() != L'\\' && pattern.back() != L'/' ) )
				pattern += L'\\';

			pattern = fs::extendedPath( pattern + L'*' );
			dir->handle = FindFirstFileExW( pattern.c_str(), FindExInfoBasic, &dir->data, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH );

			if ( dir->handle == INVALID_HANDLE_VALUE )
				dir->openError = GetLastError();
			else
				dir->pending = true;

			return 2;
		}


		int makeLink( lua_State *L ) {
			const char *oldPath = luaL_checkstring( L, 1 );
			const char *newPath = luaL_checkstring( L, 2 );
			const bool symbolic = lua_toboolean( L, 3 ) != 0;

			// The target of a symbolic link is stored as written, possibly relative.
			std::wstring target = utf8_to_wstring( oldPath );
			for ( wchar_t &c : target ) {
				if ( c == L'/' )
					c = L'\\';
			}

			const std::wstring link = toPath( newPath );
			const DWORD attrs = GetFileAttributesW( toPath( oldPath ).c_str() );
			const bool isDir = attrs != INVALID_FILE_ATTRIBUTES && ( attrs & FILE_ATTRIBUTE_DIRECTORY );

			if ( !symbolic ) {
				if ( isDir ) {
					lua_pushnil( L );
					lua_pushstring( L, "hard links to directories are not supported on Windows" );
					return 2;
				}

				if ( !CreateHardLinkW( link.c_str(), toPath( oldPath ).c_str(), nullptr ) )
					return pushWinError( L, "make_link CreateHardLink() failed" );
			} else {
				const DWORD flags = isDir ? SYMBOLIC_LINK_FLAG_DIRECTORY : 0;

				// Unprivileged creation needs developer mode; older systems reject the flag.
				if ( !CreateSymbolicLinkW( link.c_str(), target.c_str(), flags | SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE ) ) {
					if ( GetLastError() != ERROR_INVALID_PARAMETER || !CreateSymbolicLinkW( link.c_str(), target.c_str(), flags ) )
						return pushWinError( L, "make_link CreateSymbolicLink() failed" );
				}
			}

			lua_pushboolean( L, 1 );
			return 1;
		}



		// ---------------------------------------------------------------------
		// Locks and file mode
		// ---------------------------------------------------------------------

		/// FILE* of a Lua file handle (the first field of the LuaJIT io userdata).
		FILE *checkFile( lua_State *L, int index, const char *function ) {
			auto **file = static_cast<FILE **>( luaL_checkudata( L, index, "FILE*" ) );

			if ( !*file )
				luaL_error( L, "%s: closed file", function );

			return *file;
		}


		/// Lock or unlock a region. A zero length means the whole file.
		bool lockRegion( FILE *file, int mode, long start, long length ) {
			if ( length == 0 ) {
				std::fseek( file, 0, SEEK_END );
				length = std::ftell( file );
			}

			std::fseek( file, start, SEEK_SET );
			return _locking( _fileno( file ), mode, length ) != -1;
		}


		int pushLockResult( lua_State *L, bool success ) {
			if ( success ) {
				lua_pushboolean( L, 1 );
				return 1;
			}

			const int code = errno;
			lua_pushnil( L );
			pushErrnoText( L, code );
			return 2;
		}


		int lockFile( lua_State *L ) {
			FILE *file = checkFile( L, 1, "lock" );
			const char *mode = luaL_checkstring( L, 2 );
			const long start = static_cast<long>( luaL_optinteger( L, 3, 0 ) );
			const long length = static_cast<long>( luaL_optinteger( L, 4, 0 ) );

			// Windows has no shared lock here: 'r' and 'w' are both exclusive.
			if ( *mode != 'r' && *mode != 'w' && *mode != 'u' )
				return luaL_error( L, "lock: invalid mode" );

			return pushLockResult( L, lockRegion( file, *mode == 'u' ? _LK_UNLCK : _LK_NBLCK, start, length ) );
		}


		int unlockFile( lua_State *L ) {
			FILE *file = checkFile( L, 1, "unlock" );
			const long start = static_cast<long>( luaL_optinteger( L, 2, 0 ) );
			const long length = static_cast<long>( luaL_optinteger( L, 3, 0 ) );
			return pushLockResult( L, lockRegion( file, _LK_UNLCK, start, length ) );
		}


		int setMode( lua_State *L ) {
			static const int MODES[] = { _O_BINARY, _O_TEXT };
			static const char *const NAMES[] = { "binary", "text", nullptr };

			FILE *file = checkFile( L, 1, "setmode" );
			const int option = luaL_checkoption( L, 2, nullptr, NAMES );
			const int previous = _setmode( _fileno( file ), MODES[option] );

			if ( previous == -1 )
				return pushError( L, nullptr );

			lua_pushboolean( L, 1 );
			lua_pushstring( L, previous == _O_BINARY ? "binary" : "text" );
			return 2;
		}


		int unlockDir( lua_State *L ) {
			auto *lock = static_cast<LockData *>( luaL_checkudata( L, 1, LOCK_METATABLE ) );

			if ( lock->handle != INVALID_HANDLE_VALUE ) {
				CloseHandle( lock->handle );
				lock->handle = INVALID_HANDLE_VALUE;
			}

			return 0;
		}


		int lockDir( lua_State *L ) {
			const char *path = luaL_checkstring( L, 1 );

			auto *lock = static_cast<LockData *>( lua_newuserdata( L, sizeof( LockData ) ) );
			lock->handle = INVALID_HANDLE_VALUE;
			luaL_getmetatable( L, LOCK_METATABLE );
			lua_setmetatable( L, -2 );

			const std::wstring file = fs::extendedPath( utf8_to_wstring( path ) + L"\\lockfile.lfs" );

			// clang-format off
			lock->handle = CreateFileW(
				file.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS,
				FILE_ATTRIBUTE_NORMAL | FILE_FLAG_DELETE_ON_CLOSE, nullptr
			);
			// clang-format on

			if ( lock->handle == INVALID_HANDLE_VALUE ) {
				const DWORD code = GetLastError();

				if ( code == ERROR_FILE_EXISTS || code == ERROR_SHARING_VIOLATION ) {
					lua_pushnil( L );
					lua_pushstring( L, "File exists" );
					return 2;
				}

				return pushWinError( L, nullptr, code );
			}

			return 1;
		}



		// ---------------------------------------------------------------------
		// Extensions (formerly lfs.utils)
		// ---------------------------------------------------------------------

		/**
		 * @brief Check if a file or directory exists.
		 *
		 * @code{.lua}
		 * if lfs.exists( path ) then print( 'found' ) end
		 * @endcode
		 */
		int exists( lua_State *L ) {
			const char *path = luaL_checkstring( L, 1 );
			struct _stat64 info;
			lua_pushboolean( L, _wstat64( toPath( path ).c_str(), &info ) == 0 );
			return 1;
		}


		/**
		 * @brief Replace backslashes with forward slashes.
		 *
		 * @code{.lua}
		 * lfs.normalize( 'a\\b' ) --> 'a/b'
		 * @endcode
		 */
		int normalize( lua_State *L ) {
			luaL_gsub( L, luaL_checkstring( L, 1 ), "\\", "/" );
			return 1;
		}


		/**
		 * @brief Parent part of a path, keeping the trailing slash.
		 *
		 * Returns the argument when there is no parent.
		 *
		 * @code{.lua}
		 * lfs.dirname( 'C:\\a\\b' ) --> 'C:/a/'
		 * @endcode
		 */
		int dirName( lua_State *L ) {
			const char *original = luaL_checkstring( L, 1 );
			const std::string path = luaL_gsub( L, original, "\\", "/" );
			const size_t last = path.find_last_not_of( '/' );

			if ( last == std::string::npos ) {
				lua_pushstring( L, path.c_str() );
				return 1;
			}

			const size_t slash = path.rfind( '/', last );

			if ( slash == std::string::npos )
				lua_pushstring( L, original );
			else
				lua_pushlstring( L, path.c_str(), slash + 1 );

			return 1;
		}


		/**
		 * @brief Create a directory and every missing parent.
		 *
		 * @code{.lua}
		 * local ok, err = lfs.rmkdir( rain:var( '#CURRENTPATH#' ) .. 'cache/icons' )
		 * @endcode
		 */
		int makeDirs( lua_State *L ) {
			const char *text = luaL_checkstring( L, 1 );

			std::wstring path = utf8_to_wstring( text );
			for ( wchar_t &c : path ) {
				if ( c == L'/' )
					c = L'\\';
			}

			while ( !path.empty() && path.back() == L'\\' )
				path.pop_back();

			path = fs::extendedPath( path );

			if ( !fs::CreateDirectoryTree( path ) ) {
				const DWORD code = GetLastError();
				lua_pushfstring( L, "mkdir: unable to create '%s'", text );
				return pushWinError( L, lua_tostring( L, -1 ), code );
			}

			lua_pushboolean( L, 1 );
			return 1;
		}


		/**
		 * @brief Open the Windows folder selection dialog (blocks the skin).
		 *
		 * @code{.lua}
		 * local folder = lfs.selectFolder( 'Choose a folder' )
		 * @endcode
		 */
		int selectFolder( lua_State *L ) {
			auto *measure = static_cast<Measure *>( lua_touserdata( L, lua_upvalueindex( 1 ) ) );
			const char *title = luaL_optstring( L, 1, "Select a folder" );
			const lua_Integer fallback = BIF_RETURNONLYFSDIRS | ( std::strchr( title, '\n' ) ? BIF_STATUSTEXT : 0 );
			const UINT flags = static_cast<UINT>( luaL_optinteger( L, 2, fallback ) );

			const std::wstring wideTitle = utf8_to_wstring( title );
			wchar_t display[MAX_PATH] = {};

			BROWSEINFOW info{};
			info.hwndOwner = measure ? measure->hwnd : nullptr;
			info.pszDisplayName = display;
			info.lpszTitle = wideTitle.c_str();
			info.ulFlags = flags;

			PIDLIST_ABSOLUTE pidl = SHBrowseForFolderW( &info );

			if ( !pidl ) {
				lua_pushnil( L );
				return 1;
			}

			std::wstring path( 32768, L'\0' );
			const BOOL ok = SHGetPathFromIDListEx( pidl, path.data(), static_cast<DWORD>( path.size() ), GPFIDL_DEFAULT );
			CoTaskMemFree( pidl );

			if ( !ok ) {
				lua_pushnil( L );
				return 1;
			}

			path.resize( wcslen( path.c_str() ) );
			pushWide( L, path );
			return 1;
		}


		/**
		 * @brief Save the icon of a file, folder or Shell item as a PNG.
		 *
		 * The first argument is a path or a Shell name. Missing folders of the
		 * output are created. Size goes from 16 to 256 (default 48).
		 *
		 * @code{.lua}
		 * local ok, err = lfs.icon( 'C:/Windows/notepad.exe', cache .. 'notepad.png', 64 )
		 * @endcode
		 */
		int icon( lua_State *L ) {
			const char *source = luaL_checkstring( L, 1 );
			const char *output = luaL_checkstring( L, 2 );
			const lua_Integer size = luaL_optinteger( L, 3, 48 );
			luaL_argcheck( L, size >= 16 && size <= 256, 3, "size must be between 16 and 256" );

			// The Shell parser only accepts backslashes.
			std::wstring from = utf8_to_wstring( source );
			std::wstring to = utf8_to_wstring( output );

			for ( std::wstring *path : { &from, &to } ) {
				for ( wchar_t &c : *path ) {
					if ( c == L'/' )
						c = L'\\';
				}
			}

			const HRESULT hr = SaveIcon( from, fs::extendedPath( to ), static_cast<UINT>( size ) );

			if ( FAILED( hr ) ) {
				lua_pushfstring( L, "cannot extract icon from '%s'", source );
				return pushWinError( L, lua_tostring( L, -1 ), static_cast<DWORD>( hr ) );
			}

			lua_pushboolean( L, 1 );
			return 1;
		}


		/**
		 * @brief Capacity and free space of the drive that holds a folder.
		 *
		 * @code{.lua}
		 * local disk = lfs.space( 'C:/' ) -- { total =, used =, free = }
		 * @endcode
		 */
		int space( lua_State *L ) {
			const char *path = luaL_checkstring( L, 1 );
			ULARGE_INTEGER available, total, free;

			if ( !GetDiskFreeSpaceExW( toPath( path ).c_str(), &available, &total, &free ) ) {
				const DWORD code = GetLastError();
				lua_pushfstring( L, "cannot read the disk of '%s'", path );
				return pushWinError( L, lua_tostring( L, -1 ), code );
			}

			lua_createtable( L, 0, 3 );
			lua_pushnumber( L, static_cast<lua_Number>( total.QuadPart ) );
			lua_setfield( L, -2, "total" );
			lua_pushnumber( L, static_cast<lua_Number>( free.QuadPart ) );
			lua_setfield( L, -2, "free" );
			lua_pushnumber( L, static_cast<lua_Number>( total.QuadPart - free.QuadPart ) );
			lua_setfield( L, -2, "used" );
			return 1;
		}


		// clang-format off
		const luaL_Reg FUNCTIONS[] = {
			{ "attributes",        attributes },
			{ "chdir",             changeDir },
			{ "currentdir",        currentDir },
			{ "dir",               dirIterator },
			{ "link",              makeLink },
			{ "lock",              lockFile },
			{ "lock_dir",          lockDir },
			{ "mkdir",             makeDir },
			{ "rmdir",             removeDir },
			{ "setmode",           setMode },
			{ "symlinkattributes", symlinkAttributes },
			{ "touch",             touch },
			{ "unlock",            unlockFile },
			{ "dirname",           dirName },
			{ "exists",            exists },
			{ "icon",              icon },
			{ "normalize",         normalize },
			{ "rmkdir",            makeDirs },
			{ "space",             space },
			{ nullptr, nullptr }
		};
		// clang-format on


		/// Metatable with a method table in __index and a __gc finalizer.
		void createMetatable( lua_State *L, const char *name, const luaL_Reg *methods, lua_CFunction gc ) {
			if ( luaL_newmetatable( L, name ) ) {
				lua_newtable( L );
				luaL_setfuncs( L, methods, 0 );
				lua_setfield( L, -2, "__index" );
				lua_pushcfunction( L, gc );
				lua_setfield( L, -2, "__gc" );
			}

			lua_pop( L, 1 );
		}

	} // namespace



	int luaopen_lfs( lua_State *L ) {
		static const luaL_Reg DIR_METHODS[] = { { "next", dirNext }, { "close", dirClose }, { nullptr, nullptr } };
		static const luaL_Reg LOCK_METHODS[] = { { "free", unlockDir }, { nullptr, nullptr } };

		createMetatable( L, DIR_METATABLE, DIR_METHODS, dirClose );
		createMetatable( L, LOCK_METATABLE, LOCK_METHODS, unlockDir );

		lua_newtable( L );
		luaL_setfuncs( L, FUNCTIONS, 0 );

		lua_pushvalue( L, lua_upvalueindex( 1 ) );
		lua_pushcclosure( L, selectFolder, 1 );
		lua_setfield( L, -2, "selectFolder" );

		RegisterStats( L, static_cast<Measure *>( lua_touserdata( L, lua_upvalueindex( 1 ) ) ) );

		lua_pushliteral( L, "LuaFileSystem 1.9.0 (RainJIT)" );
		lua_setfield( L, -2, "_VERSION" );

		return 1;
	}



	void RegisterModule( lua_State *L, Measure *measure ) {
		lua_getglobal( L, "package" );
		lua_getfield( L, -1, "preload" );

		lua_pushlightuserdata( L, measure );
		lua_pushcclosure( L, luaopen_lfs, 1 );
		lua_setfield( L, -2, "lfs" );

		lua_pop( L, 2 );
	}

} // namespace lfs
