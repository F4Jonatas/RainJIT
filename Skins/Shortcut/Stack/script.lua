
--- Files of a folder shown as a stack that opens from a tile, as in macOS.
-- The tile (`../stack.ini`) activates this skin and leaves in its depot where it
-- is. The window covers the tile and the stack: the items start on the tile,
-- move to their places, and go back before the skin is unloaded.
--
-- The places and the background of each style are in `layouts/`.
--
-- @author F4Jonatas
-- @license GPL v2.0 License

local current = rain:var( '#CURRENTPATH#' )

-- `tools`, `icons` and `stylemenu` live in the folder of the tile
package.path = current .. '..\\?.lua;' .. package.path

local lfs       = require( 'lfs' )
local depot     = require( 'depot' )
local meter     = require( 'meter' )
local animate   = require( 'meter.animate' )
local popupmenu = require( 'menu.popupmenu' )
local hotkey    = require( 'hotkey' )
local tooltip   = require( 'tooltip' )
local monitor   = require( 'winapi.monitor' )
local cor       = require( 'cor' )
local tools     = require( 'tools' )
local icons     = require( 'icons' )
local stylemenu = require( 'stylemenu' )


local SCALE    = tonumber( rain:var( '#SCALE#' )) or 1
-- Same size as the Shortcut skin, to read the same icon cache
local ICON     = math.floor( 32 * SCALE )
local FONT     = 7 * SCALE
local ICONPATH = current .. '..\\icons\\'
local SLOTS    = 9

local MARGIN = 14 * SCALE  -- room for the overshoot and the tilt
local EDGE   = 4 * SCALE   -- between the stack and the edge of the screen

-- Name of an icon, for the styles without labels
local TIP = {
	font = 'Bahnschrift', fontSize = 10, textColor = 0xFFFFFFFF,
	backgroundColor = 0x181E38EE, borderWidth = 0, radius = 6,
	margin = { 10, 5, 10, 5 }, fadeDuration = 120
}


-- The depot of the tile
local parent   = rain:var( 'CURRENTCONFIG' ):match( '^(.*)\\[^\\]+$' )
local tileFile = rain:var( '#@#' ) .. 'depot\\' .. parent .. '\\main.depot'
local request  = depot( 'request', tileFile )
local dp       = depot( 'stack', tileFile )
local path     = dp:get( 'path', rain:var( 'SKINSPATH' ))
local style    = stylemenu.value( dp:get( 'view' ))


local items     = {}
local offset    = 0
local places    = {}
local progress  = {}    -- of each item, from the tile (0) to its place (1)
local fade      = 0     -- of the background
local slide     = 0     -- page change: 1 just changed, 0 in place
local slideSide = 1
local moving    = {}    -- animations of the opening or of the closing
local remaining = 0     -- seconds of animation left
local deadzone  = 0     -- seconds left of ignoring the mouse on the items
local frames            -- animation that draws while the others run
local hover
local tip       -- tooltip, created on the first use
local layout, env, origin
local zoom      = 1     -- pixels of the screen for each unit of the skin
local closing  = false
local reopen   = false
local done     = false
local focused  = false
local menuOpen = false
local escape

local cells, iconMeters, labels = {}, {}, {}

for index = 1, SLOTS do
	cells[ index ]      = meter( 'cell' .. index )
	iconMeters[ index ] = meter( 'icon' .. index )
	labels[ index ]     = meter( 'label' .. index )
end



local function set( name, option, value )
	rain:bang( '!setOption', name, option, value )
end



local function update( name )
	rain:bang( '!updateMeter', name )
end



local function show( name, visible )
	rain:bang( visible and '!showMeter' or '!hideMeter', name )
end



local function clamp( value, low, high )
	return math.max( low, math.min( value, high ))
end



--- Shape text of a rounded rectangle.
local function rectangle( x, y, w, h, radius, color )
	return string.format(
		'Rectangle %.2f, %.2f, %.2f, %.2f, %.2f | Fill Color %s | StrokeWidth 0',
		x, y, w, h, radius or 0, color
	)
end



--- `TransformationMatrix` that turns and scales around a point of the skin.
local function matrix( x, y, angle, scale )
	local radians = math.rad( angle )
	local a, b = scale * math.cos( radians ), scale * math.sin( radians )

	return string.format( '%.6f;%.6f;%.6f;%.6f;%.3f;%.3f',
		a, b, -b, a, x - ( a * x - b * y ), y - ( b * x + a * y ))
end



--- Width of a text in the font of the labels.
local function measure( text )
	set( 'probe', 'text', text )
	update( 'probe' )

	local width = tonumber( rain:var( '[probe:W]' ))

	if not width or width <= 0 then
		-- UTF-8 characters, not bytes
		width = select( 2, text:gsub( '[^\128-\191]', '' )) * FONT * 0.75
	end

	return width
end



--- Name of the folder.
local function folderName()
	return path and ( path:match( '([^\\/]+)[\\/]*$' ) or path ) or 'No folder'
end



--- Where a point of an item is, on its way from the tile.
local function onTheWay( point, amount )
	local start = layout.start
	local shift = slide * slideSide * 30 * SCALE

	return
		start.x + ( point.x - start.x ) * amount + shift,
		start.y + ( point.y - start.y ) * amount
end



--- Draw an item at its current progress.
-- @tparam number index Slot.
-- @return (table) Center of its icon, in screen coordinates of the skin.
local function render( index )
	local place = places[ index ]
	local amount = progress[ index ] or 0
	local alpha = clamp( amount, 0, 1 ) * ( 1 - slide )
	local over = hover == index

	local iconX, iconY = onTheWay( place.icon, amount )
	local x, y = iconX - origin.x, iconY - origin.y
	local name = 'icon' .. index

	set( name, 'x', x - ICON / 2 )
	set( name, 'y', y - ICON / 2 )
	set( name, 'imageAlpha', math.floor( 255 * alpha ))
	set( name, 'transformationMatrix', matrix( x, y, place.icon.angle * amount, over and 1.14 or 1 ))
	update( name )

	local label = place.label

	if label then
		local lx, ly = onTheWay( label, amount )
		lx, ly = lx - origin.x, ly - origin.y
		name = 'label' .. index

		set( name, 'x', lx )
		set( name, 'y', ly )
		set( name, 'fontColor', cor.fade( label.color, alpha ))
		set( name, 'transformationMatrix', matrix( lx, ly, label.angle * amount, 1 ))
		update( name )
	end

	-- Background of the item, which also receives the mouse
	local cell = place.cell
	local cx, cy = onTheWay( cell, amount )
	cx, cy = cx - origin.x, cy - origin.y

	local left, top = cx - cell.w / 2, cy - cell.h / 2
	local hit = place.hit

	if hit then
		left, top = math.min( left, x - hit.w / 2 ), math.min( top, y - hit.h / 2 )
	end

	local color = over and cell.over or cor.fade( cell.idle, alpha, nil, 1 )
	name = 'cell' .. index

	set( name, 'x', left )
	set( name, 'y', top )
	set( name, 'shape',
		rectangle( cx - cell.w / 2 - left, cy - cell.h / 2 - top, cell.w, cell.h, cell.radius, color )
		.. string.format( ' | Rotate %.2f', cell.angle * amount ))
	set( name, 'shape2', hit
		and rectangle( x - hit.w / 2 - left, y - hit.h / 2 - top, hit.w, hit.h, 0, '0,0,0,1' )
		or  rectangle( 0, 0, 0, 0, 0, '0,0,0,0' ))
	update( name )

	return { x = iconX, y = iconY }
end



--- Show the name of an item outside of the stack, when its style asks for it.
-- The tooltip is a window of its own, which the mouse goes through.
local function showTip( index )
	local item = items[ offset + index ]
	local at = layout.tip and layout.tip( index )

	if not ( item and at ) then
		return
	end

	local x, y = at.x * zoom, at.y * zoom

	if tip then
		tip:update( item.name )
	else
		TIP.x, TIP.y = math.floor( x ), math.floor( y )
		tip = tooltip( item.name, TIP )
	end

	-- Its size is only known after it is drawn
	local size = monitor.getWindow( tip:hwnd()).window
	local w, h = size.width, size.height

	tip:move( x - w / 2 + at.dx * w / 2, y - h / 2 + at.dy * h / 2 )
end



local function hideTip()
	if tip and tip:isVisible() then
		tip:hide()
	end
end



--- Draw the background of the style.
local function decorate()
	layout.decor( fade, { offset = offset })

	for _, name in ipairs({ 'panel', 'header', 'count', 'gear', 'prev', 'next' }) do
		update( name )
	end
end



--- Draw everything.
local function paint()
	local positions = {}

	for index = 1, SLOTS do
		if places[ index ] and items[ offset + index ] then
			positions[ index ] = render( index )
		end
	end

	decorate()

	if layout.beams then
		for index = 1, layout.page do
			positions[ index ] = positions[ index ] or layout.start
		end

		layout.beams( positions, fade )
		update( 'beams' )
	end
end



--- Put on the meters the page of items that starts at `offset`.
local function fill()
	places = layout.places( offset )

	for index = 1, SLOTS do
		local item = places[ index ] and items[ offset + index ]

		if item then
			local place = places[ index ]

			iconMeters[ index ]:image( icons.file( item, ICONPATH, ICON )):show()
			cells[ index ]:show()

			if place.label then
				local name, label = 'label' .. index, place.label

				set( name, 'stringAlign', label.align )
				set( name, 'clipString', label.clip )
				set( name, 'w', label.w or '' )
				set( name, 'h', label.h or '' )
				labels[ index ]:text( item.name ):show()

			else
				labels[ index ]:hide()
			end

		else
			iconMeters[ index ]:hide()
			labels[ index ]:hide()
			cells[ index ]:hide()
		end
	end
end



--- Animate a number of the script.
-- @tparam function write Receives each value.
local function move( from, to, delay, duration, easing, write )
	local target = {
		value = function( _, value ) write( tonumber( value )) end
	}

	remaining = math.max( remaining, delay + duration + 0.05 )

	return animate( target, duration * 1000, easing )
		:from({ value = from })
		:to({ value = to })
		:delay( delay * 1000 )
		:play()
end



--- After the last frame: unload the skin when it was closing.
local function settle()
	remaining, deadzone = 0, 0

	if not closing then
		return
	end

	done = true

	-- Another style or folder: load again and open with it
	if reopen then
		request:set( 'open', true )
		rain:bang( '!refresh' )
	else
		rain:bang( '!deactivateConfig' )
	end
end



--- Draw the items on each frame until the longest animation ends.
-- The values are all written when its `onupdate` runs.
local function run()
	local total = remaining

	if frames then
		frames:pause()
	end

	frames = animate({ time = function() end }, total * 1000 )
		:from({ time = 0 })
		:to({ time = 1 })
		:onupdate( function( self )
			local left = total * ( 1 - self.progress )

			deadzone = deadzone - ( remaining - left )
			remaining = left
			paint()
		end )
		:onfinish( settle )
		:play()
end



--- Open or close the folder drawn on the tile.
local function folderOpen( state )
	rain:bang( '!commandMeasure', 'lua', 'setOpen(' .. tostring( state ) .. ')', parent )
end



--- Play the animations back and unload the skin.
function close()
	if closing or not layout then
		return
	end

	closing = true
	hover = nil
	hideTip()
	folderOpen( false )

	for _, animation in ipairs( moving ) do
		animation:pause()
	end

	moving, remaining = {}, 0

	moving[ 1 ] = move( fade, 0, 0, 0.18, 'inQuad', function( value ) fade = value end )

	for index = 1, layout.page do
		local delay = ( layout.page - index ) * layout.stagger / 4

		moving[ #moving + 1 ] = move( progress[ index ] or 0, 0, delay, 0.18, 'inCubic',
			function( value ) progress[ index ] = value end )
	end

	run()
end



--- Show another page of items.
local function turnPage( direction )
	if closing then
		return
	end

	local step = layout.step
	local last

	if layout.paged then
		last = math.max( 0, math.floor(( #items - 1 ) / step ) * step )
	else
		last = math.max( 0, #items - layout.page )
	end

	local target = clamp( offset + direction * step, 0, last )

	if target == offset then
		return
	end

	offset, hover = target, nil
	hideTip()

	if layout.paged then
		slide, slideSide = 1, direction
		move( 1, 0, 0, 0.18, 'outCubic', function( value ) slide = value end )
		run()
	end

	fill()
	paint()
	rain:bang( '!redraw' )
end



--- Open or run an item, then close the stack.
local function open( index )
	local item = items[ offset + index ]

	if item then
		rain:bang( '["' .. item.filePath .. '"]' )
		close()
	end
end



--- Run something that shows a window, without unloading the skin under it.
local function modal( action )
	menuOpen = true
	local ok, message = pcall( action )
	menuOpen = false

	if not ok then
		print.error( message )
	end
end



--- Menu of the settings button.
local function openSettings()
	local styles = stylemenu.build( style, function( value )
		dp:set( 'view', value )
		reopen = true
		close()
	end )

	popupmenu( rain.hwnd )
		:sub( styles, 'Stack Style' )
		:add( '---' )
		:add( 'Select Folder', function()
			local folder = lfs.selectFolder( 'Please select a folder for the Stack Skin.' )

			if folder then
				dp:set( 'path', folder )
				rain:bang( '!commandMeasure', 'lua', 'reload()', parent )
				reopen = true
				close()
			end
		end )
		:add( 'Open Folder', function()
			rain:bang( '["' .. path .. '"]' )
			close()
		end )
		:show()
end



local function onWheel( _, event )
	turnPage( event.type == 'wheeldown' and 1 or -1 )
end



local function start()
	items = path and tools.listdir( path ) or {}

	rain:bang( '!keepOnScreen', 0 )
	rain:bang( '!draggable', 0 )
	rain:bang( '!zPos', 1 )
	rain:bang( '!fadeDuration', 0 )

	local x, y = request:get( 'x', 0 ), request:get( 'y', 0 )
	local w, h = request:get( 'w', 0 ), request:get( 'h', 0 )

	-- On the monitor of the tile first, so the scale is the one of that monitor
	rain:bang( '!move', x, y )

	local scale = rain:scale()
	local work  = monitor.getWindow( rain:getSkin( parent )).work
	zoom = scale

	-- Everything below is in skin units
	local tile = { x = x / scale, y = y / scale, w = w / scale, h = h / scale }
	local area = {
		left  = work.left / scale,  top    = work.top / scale,
		right = work.right / scale, bottom = work.bottom / scale
	}

	env = {
		scale = SCALE, icon = ICON, edge = EDGE,
		tile = tile, area = area,
		up = tile.y + tile.h / 2 > ( area.top + area.bottom ) / 2,
		total = #items,
		title = folderName(),

		name = function( index ) return items[ index ] and items[ index ].name or '' end,
		left = function( value ) return value - origin.x end,
		top = function( value ) return value - origin.y end,

		set = set, show = show, clamp = clamp,
		rectangle = rectangle, measure = measure,

		--- Write a centered text of the background.
		text = function( name, value, centerX, centerY, alpha, color, width )
			set( name, 'text', value )
			set( name, 'x', centerX - origin.x )
			set( name, 'y', centerY - origin.y )
			set( name, 'w', width or '' )
			set( name, 'fontColor', cor.fade( color, alpha ))
			show( name, true )
		end
	}

	origin = { x = 0, y = 0 }
	layout = require( 'layouts.' .. style )( env )

	-- The window covers the tile and everything the style draws
	local left, top, right, bottom = tile.x, tile.y, tile.x + tile.w, tile.y + tile.h

	for _, box in ipairs( layout.bounds ) do
		left, top = math.min( left, box.x ), math.min( top, box.y )
		right, bottom = math.max( right, box.x + box.w ), math.max( bottom, box.y + box.h )
	end

	origin = { x = left - MARGIN, y = top - MARGIN }

	set( 'canvas', 'w', right - left + 2 * MARGIN )
	set( 'canvas', 'h', bottom - top + 2 * MARGIN )
	update( 'canvas' )

	fill()
	paint()
	rain:bang( '!redraw' )

	rain:bang( '!move', math.floor( origin.x * scale + 0.5 ), math.floor( origin.y * scale + 0.5 ))

	moving[ 1 ] = move( 0, 1, 0, 0.18, 'outQuad', function( value ) fade = value end )

	for index = 1, layout.page do
		moving[ #moving + 1 ] = move( 0, 1, ( index - 1 ) * layout.stagger, layout.duration, layout.ease,
			function( value ) progress[ index ] = value end )
	end

	-- The items come out from under the mouse, which would act on them
	deadzone = remaining / 2
	run()

	folderOpen( true )
end



-- Skin meter events
for index = 1, SLOTS do
	cells[ index ]:event( 'over leave', function( _, event )
		if not closing and deadzone <= 0 and layout and places[ index ] then
			if event.type == 'over' then
				hover = index
				showTip( index )
			else
				hover = nil
				hideTip()
			end

			render( index )
			rain:bang( '!redraw' )
		end
	end )

	cells[ index ]:event( 'leftup', function()
		if deadzone <= 0 then
			open( index )
		end
	end )

	cells[ index ]:event( 'rightup', function()
		local item = items[ offset + index ]

		if item and not closing and deadzone <= 0 then
			hideTip()
			modal( function() tools.contextMenu( rain.hwnd, item.filePath ) end )
		end
	end )

	cells[ index ]:event( 'wheelup wheeldown', onWheel )
end

meter( 'panel' ):event( 'wheelup wheeldown', onWheel )
meter( 'header' ):event( 'leftup', function() close() end )
meter( 'prev' ):event( 'leftup', function() turnPage( -1 ) end )
meter( 'next' ):event( 'leftup', function() turnPage( 1 ) end )
meter( 'gear' ):event( 'leftup', function()
	if not closing then
		modal( openSettings )
	end
end )

escape = hotkey.keyboard({
	vk = 'VK_ESCAPE',
	on = 'press',
	focus = true,
	callback = function() close() end
})



--- Whether the tile has the focus. Called by the tile.
function tileFocus( state )
	tileFocused = state
end



function rain:init()
	-- Loaded without the tile, such as when Rainmeter starts
	if not request:get( 'open', false ) then
		done = true
		rain:bang( '!deactivateConfig' )
		return
	end

	request:set( 'open', false )
	start()
end



function rain:update()
	if done or closing or not layout or menuOpen then
		return
	end

	-- Closes when the focus leaves both the stack and its tile
	if rain:isFocused() or tileFocused then
		focused = true

	elseif focused then
		close()
	end
end
