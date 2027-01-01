

local meter   = require( 'meter' )
local cor     = require( 'cor' )
local battery = require( 'battery' )
local details = require( 'details' )
local effect  = require( 'effect' )


local SCALE = rain:var( 'SCALE' )
local WIDTH = rain:var( 'WIDTH' )

-- level color: linear hue, red up to MINIMUM
local MINIMUM = 20
local MAXIMUM = 80  -- divisor of the hue rate, not a cap
local GREEN   = 130 -- hue reached at 100%

-- BatteryFlag bits of SYSTEM_POWER_STATUS
local FLAG_CHARGING   = 8
local FLAG_NO_BATTERY = 128

local UNKNOWN_TIME = 0xFFFFFFFF

-- the `Q` values follow the Rainmeter order: end point, then control point
local BOLT = 'M22.991 23.503Q21.496 22.008 22.991 22.008H18L25 9V14.636Q26.474 16.131 24.979 16.131H30L23 29Z'


local body    = meter( 'body' )
local title   = meter( 'title' )
local content = meter( 'content' )


local function px( value )
	return value * SCALE
end


body:add()
	:rectangle( px( 15 ), px( 95 ), WIDTH - px( 30 ), px( 40 ), px( 8.5 ))
	:fill( 140, 140, 140, 20 )
	:strokewidth( px( 1 ))
	:strokecolor( 255,255,255,100 )
	:strokelinejoin( 'round' )


local fill = body:add()


local bolt = body:add()
	:path(( BOLT:gsub( '[%d%.]+', px )))
	:fill( 0,0,0 )


local function duration( seconds, suffix )
	if seconds == UNKNOWN_TIME then
		return 'calculating'
	end

	return string.format(
		'%dh %02dm %s',
		math.floor( seconds / 3600 ),
		math.floor(( seconds % 3600 ) / 60 ),
		suffix
	)
end


local last

-- Sets the options of the meters. Returns false when nothing changed.
local function redraw()
	local flag    = battery.BatteryFlag
	local level   = battery.BatteryLifePercent
	local seconds = battery.BatteryLifeTime
	local toFull  = battery.TimeToFull
	local plugged = battery.ACLineStatus == 1

	local state = table.concat({ battery.ACLineStatus, flag, level, seconds, toFull }, ':' )

	if state == last then
		return false
	end

	last = state

	-- an unknown flag (255) or level (255) is shown as no battery
	local missing = bit.band( flag, FLAG_NO_BATTERY ) ~= 0 or level > 100
	local percent = missing and 0 or level / 100
	local r, g, b = 140, 140, 140

	if not missing then
		r, g, b = cor.hsv2rgb( cor.levelhue( level, MINIMUM, MAXIMUM, GREEN ), 1, 1 )
	end

	fill:fill( r, g, b ):rectangle( px( 16 ), px( 96 ), ( WIDTH - px( 32 )) * percent, px( 38 ), px( 8 ))
	body:lgradient( '90|'.. cor.rgb2str( r, g, b, 150 ) ..';-1|0,0,0,0;1' )

	if plugged then
		bolt:fill( cor.hsv2rgb( 91, 1, 1 ))
	else
		bolt:fill( r, g, b )
	end

	local charging = not missing and bit.band( flag, FLAG_CHARGING ) ~= 0

	title:text( charging and 'Charging...' or 'Battery' )

	if missing then
		content:text( 'No battery' )
	elseif charging and level < 100 then
		content:text( level ..'% — '.. duration( toFull, 'to full' ))
	elseif plugged and level == 100 then
		content:text( level ..'% — full' )
	elseif plugged then
		-- on AC and not charging: it stopped at the charge limit of the computer
		content:text( level ..'% — limit reached' )
	else
		content:text( level ..'% — '.. duration( seconds, 'left' ))
	end

	return true
end


local function refresh()
	if redraw() then
		body:update()
		title:update()
		content:update()
	end
end



-- Context menu of the skin
function ToggleGlass()
	effect.toggle()
end



function rain:init()
	effect.init()

	last = nil
	refresh()

	details.bind( body, battery )
end



function rain:update()
	battery()
	refresh()
end



redraw()
