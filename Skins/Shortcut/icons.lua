
--- Icons of the items of a folder, extracted once and kept as PNG files.
-- Shared by the Shortcut and Stack skins, so both read the same cache.
--
-- @module icons
-- @author F4Jonatas
-- @license GPL v2.0 License

local bit = require( 'bit' )
local lfs = require( 'lfs' )


-- Types whose icon belongs to each file, not to the extension.
local ownIcon = {
	exe = true, lnk = true, url = true, ico = true, cur = true, ani = true,
	scr = true, msc = true, cpl = true, [ 'appref-ms' ] = true
}


local M = {}



--- Short name for a cache file, made of two string hashes.
-- @tparam string text
-- @treturn string 16 hexadecimal digits.
local function hash( text )
	local a, b = 0, 0

	for i = 1, #text do
		local byte = text:byte( i )
		a = bit.tobit( a * 31  + byte )
		b = bit.tobit( b * 131 + byte )
	end

	return bit.tohex( a ) .. bit.tohex( b )
end



--- Image to show for an item, extracting its icon on first use.
-- Folders use `folder.png`, and an image named after an extension in `dir`
-- replaces the system icon of that type.
--
-- @tparam table item Entry returned by `tools.listdir`.
-- @tparam string dir Icons folder, ending with a slash.
-- @tparam number size Side of the icon in pixels.
-- @treturn string Path of a PNG file.
--
-- @usage
-- local dir  = rain:var( '#CURRENTPATH#icons/' )
-- local path = icons.file( item, dir, 48 )
function M.file( item, dir, size )
	if item.type == 'folder' then
		return dir .. 'folder.png'
	end

	local ext = item.ext and item.ext:lower()
	local key

	if item.type == 'application' or not ext or ownIcon[ ext ] then
		-- The date makes the icon follow an updated program.
		key = hash( item.filePath .. '|' .. ( lfs.attributes( item.filePath, 'modification' ) or 0 ))

	else
		-- An image in the icons folder replaces the system one.
		local custom = dir .. ext .. '.png'
		if lfs.exists( custom ) then return custom end
		key = 'ext-' .. ext
	end

	local cached = dir .. 'cache/' .. key .. '-' .. size .. '.png'

	if lfs.exists( cached ) or lfs.icon( item.filePath, cached, size ) then
		return cached
	end

	return dir .. 'unknown.png'
end



return M
