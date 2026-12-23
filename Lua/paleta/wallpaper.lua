--- paleta/wallpaper.lua
-- Finds the image of the Windows wallpaper.
--
-- The sources are asked from the fastest to the slowest one:
--
-- 1. the path that Windows registers (`SystemParametersInfo`);
-- 2. the copy that Windows keeps in `Themes\TranscodedWallpaper`;
-- 3. the `IDesktopWallpaper` interface (Windows 8).
--
-- Only the interface knows the monitors, so it comes first when one is given.
--
-- @submodule paleta
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License

local ffi = require( 'ffi' )
-- Also declares the COM functions used here.
local wic = require( 'paleta.wic' )

ffi.cdef[[
	int __stdcall SystemParametersInfoW( unsigned int action, unsigned int size, void* data, unsigned int flags );
	unsigned long __stdcall GetFileAttributesW( const wchar_t* path );
	unsigned long __stdcall GetEnvironmentVariableW( const wchar_t* name, wchar_t* buffer, unsigned long size );
	int __stdcall WideCharToMultiByte( unsigned int page, unsigned long flags, const wchar_t* wide, int len, char* str, int size, const char* fallback, int* used );
	void __stdcall CoTaskMemFree( void* memory );
]]

local ole32 = ffi.load( 'ole32' )

local CP_UTF8 = 65001
local APARTMENT_THREADED = 2
local ALL_SERVERS = 23
local SPI_GETDESKWALLPAPER = 0x0073
local DIRECTORY = 0x10
local INVALID_ATTRIBUTES = 0xFFFFFFFF
local LENGTH = 1024

local CLSID_WALLPAPER = wic.guid( 0xc2cf3110, 0x460e, 0x4fc1, 0xb9, 0xd0, 0x8a, 0x1c, 0x0c, 0x9c, 0xc4, 0xbd )
local IID_WALLPAPER = wic.guid( 0xb92b56a9, 0x8b55, 0x4e14, 0x9a, 0x89, 0x01, 0x99, 0xbb, 0xb6, 0xf9, 0x3b )

local GET_WALLPAPER = wic.method( 4, ', const wchar_t*, wchar_t**' )
local GET_MONITOR = wic.method( 5, ', uint32_t, wchar_t**' )
local GET_COUNT = wic.method( 6, ', uint32_t*' )
local GET_RECT = wic.method( 7, ', const wchar_t*, int32_t*' )

local M = {}



local function narrow( wide )
	local size = ffi.C.WideCharToMultiByte( CP_UTF8, 0, wide, -1, nil, 0, nil, nil )
	local buffer = ffi.new( 'char[?]', size )
	ffi.C.WideCharToMultiByte( CP_UTF8, 0, wide, -1, buffer, size, nil, nil )
	return ffi.string( buffer )
end



local function isFile( path )
	if not path or path == '' then return false end

	local attributes = ffi.C.GetFileAttributesW( wic.widen( path ))
	return attributes ~= INVALID_ATTRIBUTES and bit.band( attributes, DIRECTORY ) == 0
end



--- Path that Windows registers. It is empty with a solid color.
-- @local
local function registered()
	local buffer = ffi.new( 'wchar_t[?]', LENGTH )
	if ffi.C.SystemParametersInfoW( SPI_GETDESKWALLPAPER, LENGTH, buffer, 0 ) ~= 0 then
		return narrow( buffer )
	end
end



--- Copy of the current wallpaper, a file without extension.
-- @local
local function transcoded()
	local buffer = ffi.new( 'wchar_t[?]', LENGTH )
	local length = ffi.C.GetEnvironmentVariableW( wic.widen( 'APPDATA' ), buffer, LENGTH )

	if length > 0 and length < LENGTH then
		return narrow( buffer ) .. '\\Microsoft\\Windows\\Themes\\TranscodedWallpaper'
	end
end



--- Wallpaper of the attached monitor number `monitor`, or of the first one that
-- has an image.
-- @treturn string Path, empty when there is no image, or false when the monitor
-- does not exist.
-- @local
local function search( object, monitor )
	local count = ffi.new( 'uint32_t[1]' )
	if wic.invoke( object, GET_COUNT, count ) < 0 then return end

	local name = ffi.new( 'wchar_t*[1]' )
	local path = ffi.new( 'wchar_t*[1]' )
	local rect = ffi.new( 'int32_t[4]' )
	local attached, result = 0, nil

	for i = 0, count[0] - 1 do
		if wic.invoke( object, GET_MONITOR, i, name ) >= 0 then
			-- Detached monitors are also listed, but they have no rectangle.
			if wic.invoke( object, GET_RECT, name[0], rect ) == 0 then
				attached = attached + 1

				if ( not monitor or attached == monitor ) and wic.invoke( object, GET_WALLPAPER, name[0], path ) >= 0 then
					result = narrow( path[0] )
					ole32.CoTaskMemFree( path[0] )
				end
			end
			ole32.CoTaskMemFree( name[0] )
		end

		if result and ( monitor or result ~= '' ) then return result end
	end

	if monitor and attached < monitor then return false end
	return result
end



--- Asks `IDesktopWallpaper`. Returns nil when the interface is not available.
-- @local
local function desktop( monitor )
	local initialized = ole32.CoInitializeEx( nil, APARTMENT_THREADED ) >= 0
	local out = ffi.new( 'void*[1]' )
	local result

	if ole32.CoCreateInstance( CLSID_WALLPAPER, nil, ALL_SERVERS, IID_WALLPAPER, out ) >= 0 then
		local ok, found = pcall( search, out[0], monitor )
		wic.release( out[0] )
		if ok then result = found end
	end

	if initialized then ole32.CoUninitialize() end
	return result
end



--- Finds the wallpaper image.
-- @int[opt] monitor Monitor number, from 1, in the order of Windows.
-- @treturn[1] string Absolute path (UTF-8). The file may have no extension.
-- @treturn[2] nil
-- @treturn[2] string Error message.
-- @usage local path, err = wallpaper.find()
function M.find( monitor )
	if monitor then
		local path = desktop( monitor )

		if path == false then return nil, 'Monitor ' .. monitor .. ' not found' end
		if path == '' then return nil, 'The wallpaper has no image' end
		if isFile( path ) then return path end
	end

	local path = registered()
	if isFile( path ) then return path end

	-- Without a registered image, the copy would be the one of an old wallpaper.
	if path ~= '' then
		local copy = transcoded()
		if isFile( copy ) then return copy end
	end

	local current = desktop()
	if isFile( current ) then return current end

	if path == '' or current == '' then return nil, 'The wallpaper has no image' end
	return nil, 'Wallpaper image not found'
end



return M
