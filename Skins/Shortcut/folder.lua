
--- The folder of `icons/folder.png` drawn with shapes, so it can open.
-- Closed, it is the same as the image. Opening, the front goes down and widens,
-- the back rises a little and the files show between them.
--
-- @module folder
-- @author F4Jonatas
-- @license GPL v2.0 License

local M = {}


-- Measures in the 64 x 64 box of the image
local LEFT, RIGHT   = 4.8, 58.6
local TAB, TOP      = 10.3, 15.7     -- top of the tab and of the back
local FRONT, BOTTOM = 20.8, 53.2
local RADIUS        = 5

-- Colors of the image
local BACK_COLOR  = '251,140,0'
local FRONT_COLOR = '252,180,89'

local SHEETS = {
	-- left, width, top while closed, top while open, color
	{ 12.8, 37.8, 23, 17.5, '226,228,232' },
	{ 10.2, 43.0, 25, 22.0, '240,241,244' },
	{  7.5, 48.4, 27, 26.5, '255,255,255' }
}



local function between( from, to, amount )
	return from + ( to - from ) * amount
end



--- Path of the back, with the tab.
local function back( x, y, unit, lift )
	local tab, top = TAB + lift, TOP + lift
	local points = {
		LEFT + RADIUS, tab,
		26.5, tab,
		31.5, top,
		RIGHT - RADIUS, top,
		RIGHT, top + RADIUS, RIGHT, top,
		RIGHT, BOTTOM - RADIUS,
		RIGHT - RADIUS, BOTTOM, RIGHT, BOTTOM,
		LEFT + RADIUS, BOTTOM,
		LEFT, BOTTOM - RADIUS, LEFT, BOTTOM,
		LEFT, tab + RADIUS,
		LEFT + RADIUS, tab, LEFT, tab
	}

	for i = 1, #points, 2 do
		points[ i ]     = x + points[ i ] * unit
		points[ i + 1 ] = y + points[ i + 1 ] * unit
	end

	return string.format(
		'%.2f, %.2f | LineTo %.2f, %.2f | LineTo %.2f, %.2f | LineTo %.2f, %.2f'
		.. ' | CurveTo %.2f, %.2f, %.2f, %.2f'
		.. ' | LineTo %.2f, %.2f | CurveTo %.2f, %.2f, %.2f, %.2f'
		.. ' | LineTo %.2f, %.2f | CurveTo %.2f, %.2f, %.2f, %.2f'
		.. ' | LineTo %.2f, %.2f | CurveTo %.2f, %.2f, %.2f, %.2f | ClosePath 1',
		unpack( points )
	)
end



--- Path of the front flap: a trapezoid with round corners.
local function flap( topLeft, topRight, top, bottomLeft, bottomRight, bottom, upper, lower )
	-- Step of one radius along a slanted side, from top to bottom
	local function step( from, to, radius )
		local dx, dy = to - from, bottom - top
		local length = math.sqrt( dx * dx + dy * dy )

		return dx / length * radius, dy / length * radius
	end

	local urx, ury = step( topRight, bottomRight, upper )
	local ulx, uly = step( topLeft, bottomLeft, upper )
	local lrx, lry = step( topRight, bottomRight, lower )
	local llx, lly = step( topLeft, bottomLeft, lower )

	return string.format(
		'%.2f, %.2f | LineTo %.2f, %.2f | CurveTo %.2f, %.2f, %.2f, %.2f'
		.. ' | LineTo %.2f, %.2f | CurveTo %.2f, %.2f, %.2f, %.2f'
		.. ' | LineTo %.2f, %.2f | CurveTo %.2f, %.2f, %.2f, %.2f'
		.. ' | LineTo %.2f, %.2f | CurveTo %.2f, %.2f, %.2f, %.2f | ClosePath 1',
		topLeft + upper, top,
		topRight - upper, top,
		topRight + urx, top + ury, topRight, top,
		bottomRight - lrx, bottom - lry,
		bottomRight - lower, bottom, bottomRight, bottom,
		bottomLeft + lower, bottom,
		bottomLeft - llx, bottom - lly, bottomLeft, bottom,
		topLeft + ulx, top + uly,
		topLeft + upper, top, topLeft, top
	)
end



--- Draw the folder in a Shape meter.
-- It never leaves the box of the image, so the meter takes its place as it is.
-- Update the meter after the call.
--
-- @tparam string name Shape meter.
-- @tparam number amount Opening, from `0` (closed) to `1` (open).
-- @tparam number size Side of the box, as the `w` and `h` of the image.
--
-- @usage
-- folder.draw( 'folder', 1, 48 )
-- rain:bang( '!updateMeter', 'folder' )
function M.draw( name, amount, size )
	local unit = size / 64
	local shapes = 0

	local function add( text )
		shapes = shapes + 1
		rain:bang( '!setOption', name, 'shape' .. ( shapes == 1 and '' or shapes ), text )
	end

	rain:bang( '!setOption', name, 'back', back( 0, 0, unit, -4 * amount ))
	add( 'Path back | Fill Color ' .. BACK_COLOR .. ' | StrokeWidth 0' )

	for _, sheet in ipairs( SHEETS ) do
		local top = between( sheet[3], sheet[4], amount )
		add( string.format(
			'Rectangle %.2f, %.2f, %.2f, %.2f, %.2f | Fill Color %s | StrokeWidth 0',
			sheet[1] * unit, top * unit, sheet[2] * unit, ( 44 - top ) * unit, 3.5 * unit, sheet[5]
		))
	end

	rain:bang( '!setOption', name, 'flap', flap(
		( LEFT - 4.5 * amount ) * unit, ( RIGHT + 4.5 * amount ) * unit, between( FRONT, 32, amount ) * unit,
		( LEFT + amount ) * unit, ( RIGHT - amount ) * unit, BOTTOM * unit,
		math.max( 4 * amount, 0.01 ) * unit, RADIUS * unit
	))
	add( 'Path flap | Fill Color ' .. FRONT_COLOR .. ' | StrokeWidth 0' )
end



return M
