--- Variant of the Battery skin: the current charge of the computer and of the
-- connected devices, one row for each.
--
-- @script devices
-- @author F4Jonatas
-- @license GPL v2.0 License


local meter       = require( 'meter' )
local cor         = require( 'cor' )
local utf8        = require( 'string.utf8' )
local battery     = require( 'battery' )
local peripherals = require( 'peripherals' )
local effect      = require( 'effect' )


local SCALE  = rain:var( 'SCALE'  )
local WIDTH  = rain:var( 'WIDTH'  )
local RADIUS = rain:var( 'RADIUS' )
local TOP    = rain:var( 'TOP'    )
local ROW    = rain:var( 'ROW'    )

-- rows of `inc/rows.skin.inc`
local ROWS = 6

-- level color, as in the main skin
local MINIMUM = 20
local MAXIMUM = 80
local GREEN   = 130

local FLAG_NO_BATTERY = 128

-- glyphs of Segoe Fluent Icons
local ICONS = {
	title     = utf8.char( 0xE772 ),
	computer  = utf8.char( 0xE7F8 ),
	headphone = utf8.char( 0xE7F6 ),
	mouse     = utf8.char( 0xE962 ),
	keyboard  = utf8.char( 0xE765 ),
	gamepad   = utf8.char( 0xE7FC ),
	phone     = utf8.char( 0xE8EA ),
	bluetooth = utf8.char( 0xE702 )
}


local function px( value )
	return value * SCALE
end


local body = meter( 'body' )
local note = meter( 'note' )

local rows = {}

-- the bars start empty, as their size counts in the size of the window
for index = 1, ROWS do
	rows[ index ] = {
		icon  = meter( 'icon'  .. index ),
		name  = meter( 'name'  .. index ),
		value = meter( 'value' .. index ),
		track = body:add(),
		bar   = body:add(),
		top   = TOP + ROW * ( index - 1 ) + px( 20 )
	}
end


local function colorOf( level )
	return cor.hsv2rgb( cor.levelhue( level, MINIMUM, MAXIMUM, GREEN ), 1, 1 )
end


-- The computer first, then the devices
local function collect()
	local list, ok = peripherals()

	battery()

	local level = battery.BatteryLifePercent

	if battery.BatteryFlag < FLAG_NO_BATTERY and level <= 100 then
		table.insert( list, 1, {
			name    = 'This PC',
			level   = level,
			kind    = 'computer',
			plugged = battery.ACLineStatus == 1
		})
	end

	return list, ok
end


local function footer( list, ok )
	if not ok then
		return 'Could not read devices'

	elseif #list == 0 then
		return 'No device reports battery'

	elseif #list > ROWS then
		return '+'.. ( #list - ROWS ) ..' more'

	elseif #list == 1 and list[1].kind == 'computer' then
		return 'No other devices'
	end
end


local function showRow( row, item )
	if not item then
		row.icon:hide()
		row.name:hide()
		row.value:hide()
		row.track:rectangle( 0, 0, 0, 0 )
		row.bar:rectangle( 0, 0, 0, 0 )
		return
	end

	local r, g, b = colorOf( item.level )

	-- the name comes from the device, keep it away from the bang syntax
	row.name:text(( item.name:gsub( '[%[%]#"]', '' )))
	row.value:text( item.text or ( item.level ..'%' ))
	row.icon:text( ICONS[ item.kind ] or ICONS.bluetooth )

	if item.plugged then
		row.icon:fontcolor( cor.hsv2rgb( 91, 1, 1 ))
	else
		row.icon:fontcolor( 255, 255, 255, 220 )
	end

	row.track:fill( 140, 140, 140, 50 ):rectangle( px( 15 ), row.top, WIDTH - px( 30 ), px( 5 ), px( 2.5 ))
	row.bar:fill( r, g, b ):rectangle( px( 15 ), row.top, ( WIDTH - px( 30 )) * item.level / 100, px( 5 ), px( 2.5 ))

	row.icon:show()
	row.name:show()
	row.value:show()
end


local last

-- Returns false when nothing changed
local function redraw()
	local list, ok = collect()
	local state = { tostring( ok )}

	for _, item in ipairs( list ) do
		state[ #state + 1 ] = table.concat({ item.name, item.level, tostring( item.plugged )}, ':' )
	end

	state = table.concat( state, '|' )

	if state == last then
		return false
	end

	last = state

	local count = math.min( #list, ROWS )

	for index, row in ipairs( rows ) do
		showRow( row, list[ index ])
	end

	local text   = footer( list, ok )
	local height = TOP + ROW * count + px( text and 20 or 4 )

	body:rectangle( 0, 0, WIDTH, height, RADIUS )

	-- tint of the first row, as in the main skin
	local r, g, b = 140, 140, 140

	if list[1] then
		r, g, b = colorOf( list[1].level )
	end

	body:lgradient( '90|'.. cor.rgb2str( r, g, b, 150 ) ..';-1|0,0,0,0;1' )

	if text then
		note:option( 'y', TOP + ROW * count + px( 8 ))
		note:text( text )
		note:show()
	else
		note:hide()
	end

	return true
end


local function refresh()
	if not redraw() then
		return false
	end

	body:update()
	note:update()

	for _, row in ipairs( rows ) do
		row.icon:update()
		row.name:update()
		row.value:update()
	end

	return true
end



-- Context menu of the skin
function ToggleGlass()
	effect.toggle()
end



function rain:init()
	effect.init()

	local title = meter( 'titleIcon' )
	title:text( ICONS.title )
	title:update()

	refresh()

	-- the next cycle of the skin would take some seconds
	rain:bang( 'redraw' )
end



function rain:update()
	refresh()
end
