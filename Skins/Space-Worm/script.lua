--- Space Worm.
-- Ropes trail the mouse over the desktop, drawn on a single Shape meter. When
-- the mouse rests or leaves the monitor, they draw a figure eight on their own.
--
-- Port of the pen https://codepen.io/Mertl/pen/XWdyRwJ by Mertl (MIT License,
-- the default of public pens on CodePen).
--
-- @script space-worm
-- @author F4Jonatas
-- @license GPL v2.0 License


local ffi    = require( 'ffi' )
local hotkey = require( 'hotkey' )
local meter  = require( 'meter' )
local timer  = require( 'timer' )


local ceil, cos, floor, max, min, pi, random, sin, sqrt =
	math.ceil, math.cos, math.floor, math.max, math.min, math.pi, math.random, math.sin, math.sqrt


--- Frame of the original page, which keeps its speed at any frame rate.
local STEP = 1000 / 60

--- Radius of the ring the ropes start from, in pixels.
local RING = 50


local width, height, idleTime, detail
local canvas, ropes

--- Point the ropes are tied to, and the phase of the figure eight.
local targetX, targetY, phase = 0, 0, 0

--- Last position of the mouse on the screen.
local mouseX, mouseY, moved

local resting = 0



--- Round to one decimal, which keeps the path options short.
local function round( value )
	return floor( value * 10 + 0.5 ) / 10
end



--- Create a rope lying as a random walk from the target.
-- A fourth of them are dotted, with longer links.
--
-- @param (number) index - Position in the ring, from 0.
-- @param (number) total - Number of ropes.
-- @return (table) Rope.
local function newRope( index, total )
	local length = ( random() + 0.5 ) * 500
	local dotted = random() <= 0.25
	local link   = dotted and random() * 15 + 5 or 2
	local count  = ceil( length / link )
	local spin   = random() * 2 - 1

	local rope = {
		dotted = dotted,
		link   = link,
		count  = count,
		skip   = max( 1, floor( detail / link + 0.5 )),
		width  = dotted and random() * 1.5 + 1.5 or random() * 0.4 + 0.1,

		offset = spin * RING,
		angle  = index * 2 * pi / total,
		speed  = ( spin > 0 and 1 - spin or -1 - spin ) / 10,
		turn   = 0,

		x      = ffi.new( 'double[?]', count + 1 ),
		y      = ffi.new( 'double[?]', count + 1 ),
		points = {},
	}

	rope.x[0], rope.y[0] = targetX, targetY

	for i = 1, count do
		local angle = random() * 2 * pi

		rope.x[i] = rope.x[ i - 1 ] + link * cos( angle )
		rope.y[i] = rope.y[ i - 1 ] + link * sin( angle )
	end

	return rope
end



--- Move the start of a rope. Each link then follows the one before it and
-- keeps its length.
--
-- @param (table) rope - Rope.
-- @param (number) x - New start X.
-- @param (number) y - New start Y.
local function pull( rope, x, y )
	local xs, ys, link = rope.x, rope.y, rope.link

	xs[0], ys[0] = x, y

	for i = 1, rope.count do
		local dx, dy = xs[i] - x, ys[i] - y
		local distance = sqrt( dx * dx + dy * dy )

		if distance > 0 then
			local ratio = link / distance
			x, y = x + dx * ratio, y + dy * ratio

		else
			x = x + link
		end

		xs[i], ys[i] = x, y
	end
end



--- Advance the animation by one frame of the original page.
--
-- @param (number) [goalX] - Where the ropes go. Without it, the figure eight.
-- @param (number) [goalY] - Where the ropes go.
local function step( goalX, goalY )
	if not goalX then
		local s, c  = sin( phase ), cos( phase )
		local reach = ( height / 2 - 10 ) * sqrt( 2 ) / ( s * s + 1 )

		goalX = width / 2 + reach * c
		goalY = height / 2 + reach * c * s
	end

	targetX = targetX + ( goalX - targetX ) / 10
	targetY = targetY + ( goalY - targetY ) / 10
	phase   = phase + 0.01

	for i = 1, #ropes do
		local rope = ropes[i]

		rope.turn = rope.turn + rope.speed

		local angle = rope.angle + rope.turn

		pull( rope, targetX + rope.offset * cos( angle ), targetY + rope.offset * sin( angle ))
	end
end



--- Write the shapes of a rope, with one point every `skip` links.
--
-- @param (table) rope - Rope.
local function paint( rope )
	local xs, ys, points = rope.x, rope.y, rope.points
	local size = 0

	for i = 0, rope.count - 1, rope.skip do
		points[ size + 1 ], points[ size + 2 ] = round( xs[i] ), round( ys[i] )
		size = size + 2
	end

	local lastX, lastY = round( xs[ rope.count ]), round( ys[ rope.count ])
	points[ size + 1 ], points[ size + 2 ] = lastX, lastY

	rope.line:polyline( points )
	rope.tail:ellipse( lastX, lastY, 2 )

	if rope.head then
		rope.head:ellipse( points[1], points[2], 1 )
	end
end



--- Read the mouse, move the ropes and redraw.
--
-- @param (number) dt - Milliseconds since the previous frame.
local function frame( dt )
	local rect = rain:getRect()

	if not rect then
		return
	end

	resting = moved and 0 or resting + dt
	moved   = false

	-- no goal means the figure eight
	local goalX, goalY

	if mouseX and resting < idleTime then
		local x, y = mouseX - rect.x, mouseY - rect.y

		if x >= 0 and x < rect.w and y >= 0 and y < rect.h then
			-- the window is larger or smaller than the skin when Windows or Rainmeter scale it
			local scale = rect.w / width
			goalX, goalY = x / scale, y / scale
		end
	end

	for _ = 1, min( max( floor( dt / STEP + 0.5 ), 1 ), 6 ) do
		step( goalX, goalY )
	end

	for i = 1, #ropes do
		paint( ropes[i] )
	end

	canvas:update()
	rain:bang( 'redraw' )
end



function rain:init()
	math.randomseed( os.time())

	width    = rain:var( 'WIDTH' )
	height   = rain:var( 'HEIGHT' )
	detail   = rain:var( 'DETAIL' )
	idleTime = rain:var( 'IDLE' ) * 1000

	targetX, targetY = width / 2, height / 2

	local color = rain:var( 'COLOR' )
	local total = rain:var( 'ROPES' )

	canvas = meter( 'canvas' )
	ropes  = {}

	for index = 1, total do
		local rope = newRope( index - 1, total )

		rope.line = canvas:add()
		rope.line:fill( 'transparent' ):strokecolor( color ):strokewidth( rope.width )

		if rope.dotted then
			-- a dash without length and a round cap is a dot; the gap is in widths
			rope.line:strokedashes( 0, round( rope.link / rope.width )):strokedashcap( 'round' )

		else
			rope.head = canvas:add()
			rope.head:fill( color )
		end

		rope.tail = canvas:add()
		rope.tail:fill( color )

		ropes[ index ] = rope
	end

	-- the callback runs inside the system hook, so it only takes note
	hotkey.mouse({
		on    = 'move',
		focus = false,
		callback = function( event )
			mouseX, mouseY, moved = event.x, event.y, true
		end
	})

	-- global so that `!CommandMeasure` can read `count` and `elapsed`
	animation = timer.every( rain:var( 'INTERVAL' ), frame )
	animation:play()
end
