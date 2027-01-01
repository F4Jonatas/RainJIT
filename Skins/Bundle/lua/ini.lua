--- Reads values of INI files with the Windows profile functions, which
-- understand the UTF-16 files of Rainmeter and ignore the case of the names.
-- Nothing is written.
--
-- @module ini
-- @author F4Jonatas
-- @license GPL v2.0 License
--
-- @usage
-- local ini = require( 'ini' )
--
-- ini.get( 'D:\\Rainmeter\\Rainmeter.ini', 'Rainmeter', 'SkinPath' )

local ffi = require( 'ffi' )
require( 'string.utf8' ) -- adds string.wcs and string.mbs

ffi.cdef[[
	unsigned long GetPrivateProfileStringW(
		const wchar_t* section,
		const wchar_t* key,
		const wchar_t* fallback,
		wchar_t* result,
		unsigned long size,
		const wchar_t* path
	);

	unsigned long GetPrivateProfileSectionW(
		const wchar_t* section,
		wchar_t* result,
		unsigned long size,
		const wchar_t* path
	);
]]

local kernel = ffi.load( 'kernel32' )

-- Longest value read, in characters. A longer one is cut.
local SIZE   = 4096
local buffer = ffi.new( 'wchar_t[?]', SIZE )

-- Longest section read, in characters.
local SECTION = 32767
local lines   = ffi.new( 'wchar_t[?]', SECTION )

local ini = {}



--- Reads a value.
-- @param (string) path - Full path of the file.
-- @param (string) section - Section name, without brackets.
-- @param (string) key - Key name.
-- @return (string|nil) Value without surrounding quotes, or `nil` when it is
-- missing or empty.
function ini.get( path, section, key )
	local length = kernel.GetPrivateProfileStringW(
		string.wcs( section ),
		string.wcs( key ),
		string.wcs( '' ),
		buffer,
		SIZE,
		string.wcs( path )
	)

	if length == 0 then
		return nil
	end

	return string.mbs( buffer )
end



--- Reads a whole section, opening the file only once.
-- @param (string) path - Full path of the file.
-- @param (string) section - Section name, without brackets.
-- @return (table) Values by key, the keys in lower case, without surrounding
-- quotes. Empty values are left out. Empty when the section is missing.
function ini.section( path, section )
	local length = kernel.GetPrivateProfileSectionW(
		string.wcs( section ),
		lines,
		SECTION,
		string.wcs( path )
	)

	-- The lines come one after the other, each one ending with a null.
	local values, start = {}, 0

	while start < length do
		local line = string.mbs( lines + start )

		while lines[ start ] ~= 0 do
			start = start + 1
		end

		start = start + 1

		local key, value = line:match( '^%s*([^=]-)%s*=%s*(.-)%s*$' )

		if key then
			key   = key:lower()
			value = value:match( '^"(.*)"$' ) or value:match( "^'(.*)'$" ) or value

			if value ~= '' and values[ key ] == nil then
				values[ key ] = value
			end
		end
	end

	return values
end



return ini
