
local bit    = require( 'bit' )
local lfs    = require( 'lfs' )
local depot  = require( 'depot' )
local meter  = require( 'meter' )
local hotkey = require( 'hotkey' )
local tools  = require( 'tools' )
local glass  = require( 'glass' )


-- Forward declarations
local redraw
local keyboardEvent
local selectFolder

local iconPath    = rain:var( '#CURRENTPATH#icons/' )
-- Same size as ICONSIZE in small.ini.
local iconSize    = math.floor( 32 * ( tonumber( rain:var( '#SCALE#' )) or 1 ))
local dp          = depot()
local body        = meter( 'body' )
local useGlass    = dp:get( 'glass', true )
local skinFocused = false
local path = dp:get( 'path' )



if useGlass then
	glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })
end



local data = tools.listdir( path )
local currentItem = math.min( dp:get( 'currentItem', 1 ), #data )


hotkey.keyboard({
	vk = { 'VK_UP', 'VK_DOWN', 'VK_LEFT', 'VK_RIGHT' },
	on = 'press',
	focus = true,
	callback = function( event ) keyboardEvent( event ) end
})



function rain:init()
	-- Select a folder
	if not path then
		selectFolder()
	end
end


function rain:update( cs, dt )
	if skinFocused and not rain:isFocused() then
		skinFocused = false
		body:event( 'leave' )
	end
end



-- Skin meter events
body:event( 'over leave leftdown leftdouble wheeldown wheelup', function( self, event )
	if event.type == 'over' then
		body:lgradient( 90, '0% 179, 204, 255, 100', '100% 199, 221, 255, 80' )
		if not useGlass then
			body:strokecolor( 227, 242, 252, 127.5 )
		end
		body:update()


	elseif event.type == 'leave' then
		if skinFocused then return end

		body:fill( 0, 0, 0, 130 )
		if not useGlass then
			body:strokecolor( 0, 0, 0, 1 )
		end
		body:update()


	elseif event.type == 'leftdown' then
		skinFocused = true

		body:lgradient( 90, '0% 172, 209, 242, 180', '100% 198, 229, 247, 180' )
		if not useGlass then body:strokecolor( 229, 236, 253, 204 ) end
		body:update()


	elseif event.type == 'leftdouble' then
		rain:bang( data[ currentItem ].filePath )

	elseif event.type == 'wheeldown' or event.type == 'wheelup' then
		keyboardEvent( event )
	end
end )




keyboardEvent = function( event )
	if data.length == 0 then return end

	if event.vk == 'VK_DOWN' or event.vk == 'VK_RIGHT' or event.type == 'wheeldown' then
		if currentItem == table.getn( data ) then return end
		currentItem = currentItem + 1

	else
		if currentItem == 1 then return end
		currentItem = currentItem - 1
	end

	dp:set( 'currentItem', currentItem )
	redraw( data[ currentItem ] )
end



-- Types whose icon belongs to each file, not to the extension.
local ownIcon = {
	exe = true, lnk = true, url = true, ico = true, cur = true, ani = true,
	scr = true, msc = true, cpl = true, [ 'appref-ms' ] = true
}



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
-- @tparam table item Entry returned by `tools.listdir`.
-- @treturn string Path of a PNG file.
local function iconFile( item )
	if item.type == 'folder' then
		return iconPath .. 'folder.png'
	end

	local ext = item.ext and item.ext:lower()
	local key

	if item.type == 'application' or not ext or ownIcon[ ext ] then
		-- The date makes the icon follow an updated program.
		key = hash( item.filePath .. '|' .. ( lfs.attributes( item.filePath, 'modification' ) or 0 ))

	else
		-- An image in the icons folder replaces the system one.
		local custom = iconPath .. ext .. '.png'
		if lfs.exists( custom ) then return custom end
		key = 'ext-' .. ext
	end

	local cached = iconPath .. 'cache/' .. key .. '-' .. iconSize .. '.png'

	if lfs.exists( cached ) or lfs.icon( item.filePath, cached, iconSize ) then
		return cached
	end

	return iconPath .. 'unknown.png'
end



redraw = function( item )
	if not item then
		data = tools.listdir( path )
		item = data[1]
		if not item then return end
	end

	meter( 'text' ):text( item.name ):update()
	meter( 'icon' ):image( iconFile( item )):update()
end



function selectFolder()
	path = lfs.selectFolder(
		'Please select a folder for the Shortcut Skin.\n\n' ..
		'It will scan all folders and files that aren\'t protected by the system.'
	)

	if path then
		dp:set( 'path', path )
		redraw()
	end
end



function contextMenu()
	tools.contextMenu( rain.hwnd, data[ currentItem ].filePath )
end


redraw( data[ currentItem ])
