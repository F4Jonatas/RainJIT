

local meter   = require( 'meter' )
local depot   = require( 'depot' )
local glass   = require( 'glass' )
local cor     = require( 'cor' )
local hsl2rgb = cor.hsl2rgb
local battery = require( 'battery' )


local Format

local dp     = depot()
local WIDTH  = rain:var( 'WIDTH'  )
local HEIGHT = rain:var( 'HEIGHT' )

-- interpolação linear
local MINIMUM    = 20 -- 20% <= 0
local MAXIMUM    = 80 -- 80% >= 100
local GREEN   = 130 -- hue reached at 100%

local body    = meter( 'body' )
local title   = meter( 'title' )
local content = meter( 'content' )


if dp:get( 'glass', true ) then
	glass( rain.hwnd, { effect  = 'acrylic', corners = 'round' })
end


body:add()
	:rectangle( 15, 95, WIDTH - 30, 40, 8.5 )
	:fill( 140, 140, 140, 20 )
	:strokewidth(1)
	:strokecolor( 255,255,255,100 )
	:strokelinejoin( 'round' )


local fill = body:add()


local bolt = body:add()
	:path( 'M22.991 23.503Q22.991 22.008 21.496 22.008H18L25 9V14.636Q24.979 16.131 26.474 16.131H30L23 29Z' )
	:fill( 0,0,0 )


local redraw = function()
	local hue = cor.levelhue( battery.BatteryLifePercent, MINIMUM, MAXIMUM, GREEN )
	local percent = battery.BatteryLifePercent / 100
	local r, g, b = hsl2rgb( hue, 100, 50 )

	fill:fill( r, g ,b ):rectangle( 16, 96, ( WIDTH - 30 ) * percent, 38, 8 )
	body:lgradient( '90|'.. cor.rgb2str( r, g, b, 150 ) ..';-1|0,0,0,0;1' )

	if battery.ACLineStatus == 1 then
		bolt:fill( hsl2rgb( 91, 100, 50 ))
		title:text( 'Charging...' )
		-- content:text( battery.BatteryLifePercent ..'% • ' )

	else
		bolt:fill( r, g, b )
		title:text( 'Battery' )
	end

	content:text( battery.BatteryLifePercent ..'% — '.. Format( battery.BatteryLifeTime ))
end







function rain:update( cs, dt )
	battery()
	redraw()

	bolt:update()
	title:update()
	content:update()
end



function Format( val )
	-- UNKNOWN
	if val == 0xFFFFFFFF then return '♾️' end

	return string.format(
		'%dh %02dm',
		math.floor( val / 3600 ),
		math.floor(( val % 3600 ) / 60 )
	)
end




redraw()
