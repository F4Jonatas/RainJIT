--- Send the files of a download to the recycle bin.
-- Only files are sent, never a folder. The folders left empty below the root of
-- the download are removed.
--
-- @module recycle
-- @author F4Jonatas
-- @license GPL v2.0 License

local ffi = require( 'ffi' )
local bit = require( 'bit' )
local lfs = require( 'lfs' )
require( 'string.utf8' )


-- the 32 bit headers of Windows pack this struct
ffi.cdef([[
	typedef struct ]] .. ( ffi.abi( '64bit' ) and '' or '__attribute__((packed))' ) .. [[ {
		void*          hwnd;
		unsigned int   wFunc;
		const wchar_t* pFrom;
		const wchar_t* pTo;
		uint16_t       fFlags;
		int            fAnyOperationsAborted;
		void*          hNameMappings;
		const wchar_t* lpszProgressTitle;
	} DOWNLOADER_SHFILEOPSTRUCTW;

	int SHFileOperationW( DOWNLOADER_SHFILEOPSTRUCTW* operation );
]])


local FO_DELETE = 3

-- allow undo, no confirmation, silent, no error window, and warn when Windows
-- would delete for good, as on a drive without a recycle bin
local FLAGS = bit.bor( 0x40, 0x10, 0x4, 0x400, 0x4000 )


local function windowsPath( path )
	return ( path:gsub( '/', '\\' ))
end


local function removeEmptyFolders( paths, root )
	root = windowsPath( root ):gsub( '\\+$', '' ):lower() .. '\\'

	for _, path in ipairs( paths ) do
		local folder = path:match( '^(.*)\\' )

		-- `rmdir` fails on a folder that is not empty
		while folder and folder:lower():sub( 1, #root ) == root do
			lfs.rmdir( folder )
			folder = folder:match( '^(.*)\\' )
		end
	end
end


--- Send files to the recycle bin.
--
-- @param (table) paths Full paths, the ones that are not a file are ignored
-- @param (string) [root] Folder of the download
-- @return (boolean) `false` when a file stayed
--
-- @usage
-- local recycle = require( 'recycle' )
-- recycle({ 'D:\\Download\\movie\\movie.mkv' }, 'D:\\Download' )
return function( paths, root )
	local files, wides, length = {}, {}, 1

	for _, path in ipairs( paths ) do
		path = windowsPath( path )

		-- a relative path would depend on the folder of Rainmeter
		if ( path:match( '^%a:\\' ) or path:match( '^\\\\' )) and lfs.attributes( path, 'mode' ) == 'file' then
			local wide = string.wcs( path )

			files[ #files + 1 ] = path
			wides[ #wides + 1 ] = wide
			length = length + ffi.sizeof( wide ) / 2
		end
	end

	if #files == 0 then
		return true
	end

	-- each path ends with `\0` and the list with one more
	local list = ffi.new( 'wchar_t[?]', length )
	local position = 0

	for _, wide in ipairs( wides ) do
		ffi.copy( list + position, wide, ffi.sizeof( wide ))
		position = position + ffi.sizeof( wide ) / 2
	end

	local operation = ffi.new( 'DOWNLOADER_SHFILEOPSTRUCTW' )

	operation.hwnd   = rain.hwnd
	operation.wFunc  = FO_DELETE
	operation.pFrom  = list
	operation.fFlags = FLAGS

	local shell32 = ffi.load( 'shell32' )
	local result = shell32.SHFileOperationW( operation )

	if result ~= 0 or operation.fAnyOperationsAborted ~= 0 then
		return false
	end

	if root and root ~= '' then
		removeEmptyFolders( files, root )
	end

	return true
end
