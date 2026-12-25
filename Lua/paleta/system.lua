--- paleta/system.lua
-- Reads the accent color and the theme of Windows from the registry.
--
-- `AccentPalette`, where Windows keeps the tones of the accent color, is not
-- documented by Microsoft.
--
-- @submodule paleta
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License

local ffi = require( 'ffi' )
local wic = require( 'paleta.wic' )

ffi.cdef[[
	long __stdcall RegGetValueW( void* key, const wchar_t* subkey, const wchar_t* name, unsigned long flags, unsigned long* type, void* data, unsigned long* size );
]]

local advapi32 = ffi.load( 'advapi32' )

-- HKEY_CURRENT_USER, 0x80000001 extended with its sign.
local CURRENT_USER = ffi.cast( 'void*', ffi.cast( 'intptr_t', -0x7FFFFFFF ))
local TYPE_BINARY = 0x08
local TYPE_DWORD = 0x10

local ACCENT = 'Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Accent'
local PERSONALIZE = 'Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize'

-- Names of the colors of `AccentPalette`, in the order they are stored. As in
-- `extract()`, `Light1` is the lightest color and `Dark1` the darkest one.
local TONES = { 'Light1', 'Light2', 'Light3', 'Accent', 'Dark3', 'Dark2', 'Dark1' }

-- Eight RGBA colors. The last one is not a tone of the accent.
local PALETTE_SIZE = 32

local M = {}



--- Reads a value of the current user into `data`.
-- @treturn number Bytes read, or nil when the value does not exist.
-- @local
local function query( subkey, name, kind, data, capacity )
	local size = ffi.new( 'unsigned long[1]', capacity )

	if advapi32.RegGetValueW( CURRENT_USER, wic.widen( subkey ), wic.widen( name ), kind, nil, data, size ) == 0 then
		return size[0]
	end
end



--- Whether a theme setting selects the dark theme. Windows is light when the
-- value does not exist.
-- @local
local function isDark( name )
	local value = ffi.new( 'unsigned long[1]' )
	return query( PERSONALIZE, name, TYPE_DWORD, value, ffi.sizeof( value )) ~= nil and value[0] == 0
end



--- Reads the colors and the theme of Windows.
-- @treturn[1] table `Accent`, `Light1` to `Light3` and `Dark1` to `Dark3` as
-- `{ r, g, b }`, plus `AppsDark` and `SystemDark`.
-- @treturn[2] nil
-- @treturn[2] string Error message.
-- @usage local colors = system.read()
function M.read()
	local palette = ffi.new( 'uint8_t[?]', PALETTE_SIZE )

	if query( ACCENT, 'AccentPalette', TYPE_BINARY, palette, PALETTE_SIZE ) ~= PALETTE_SIZE then
		return nil, 'Accent palette not found'
	end

	local result = {
		AppsDark = isDark( 'AppsUseLightTheme' ),
		SystemDark = isDark( 'SystemUsesLightTheme' )
	}

	for index, name in ipairs( TONES ) do
		local offset = ( index - 1 ) * 4
		result[ name ] = { palette[ offset ], palette[ offset + 1 ], palette[ offset + 2 ] }
	end

	return result
end



return M
