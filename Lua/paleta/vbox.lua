--- paleta/vbox.lua
-- Modified Median Cut Quantization (MMCQ).
--
-- Line by line port of quantize.js, the quantizer bundled with Vibrant.js.
-- The order of the operations matters: changing it changes the resulting palette.
--
-- quantize.js Copyright 2008 Nick Rabinowitz.
-- Ported to node.js by Olivier Lesnicki.
-- Licensed under the MIT license:
--
-- Permission is hereby granted, free of charge, to any person obtaining a copy
-- of this software and associated documentation files (the "Software"), to deal
-- in the Software without restriction, including without limitation the rights
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
-- copies of the Software, and to permit persons to whom the Software is
-- furnished to do so, subject to the following conditions:
--
-- The above copyright notice and this permission notice shall be included in
-- all copies or substantial portions of the Software.
--
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
-- SOFTWARE.
--
-- @classmod VBox
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License

local floor = math.floor

-- Colors are reduced to 5 bits per channel.
local SIGBITS = 5
local RSHIFT = 8 - SIGBITS
local MULT = 2 ^ RSHIFT
local SIDE = 2 ^ SIGBITS
local MAX_ITERATIONS = 1000
local FRACT_BY_POPULATION = 0.75

local VBox = {}
VBox.__index = VBox



local function index( r, g, b )
	return ( r * SIDE + g ) * SIDE + b
end



local function new( r1, r2, g1, g2, b1, b2, histo )
	return setmetatable({
		r1 = r1, r2 = r2,
		g1 = g1, g2 = g2,
		b1 = b1, b2 = b2,
		histo = histo
	}, VBox )
end



function VBox:copy()
	return new( self.r1, self.r2, self.g1, self.g2, self.b1, self.b2, self.histo )
end



function VBox:volume()
	if not self._volume then
		self._volume = ( self.r2 - self.r1 + 1 ) * ( self.g2 - self.g1 + 1 ) * ( self.b2 - self.b1 + 1 )
	end
	return self._volume
end



function VBox:count()
	if not self._count then
		local histo, total = self.histo, 0
		for r = self.r1, self.r2 do
			for g = self.g1, self.g2 do
				for b = self.b1, self.b2 do
					total = total + ( histo[ index( r, g, b ) ] or 0 )
				end
			end
		end
		self._count = total
	end
	return self._count
end



--- Population weighted average color of the box.
-- @treturn number red
-- @treturn number green
-- @treturn number blue
function VBox:average()
	local histo = self.histo
	local total, rsum, gsum, bsum = 0, 0, 0, 0

	for r = self.r1, self.r2 do
		for g = self.g1, self.g2 do
			for b = self.b1, self.b2 do
				local count = histo[ index( r, g, b ) ] or 0
				total = total + count
				rsum = rsum + count * ( r + 0.5 ) * MULT
				gsum = gsum + count * ( g + 0.5 ) * MULT
				bsum = bsum + count * ( b + 0.5 ) * MULT
			end
		end
	end

	if total > 0 then
		return floor( rsum / total ), floor( gsum / total ), floor( bsum / total )
	end

	-- Empty box: use its center.
	return floor( MULT * ( self.r1 + self.r2 + 1 ) / 2 ),
		floor( MULT * ( self.g1 + self.g2 + 1 ) / 2 ),
		floor( MULT * ( self.b1 + self.b2 + 1 ) / 2 )
end



--- Stable insertion sort, matching the stable Array.sort of current browsers.
-- @local
local function sort( list, key )
	for i = 2, #list do
		local item = list[i]
		local value = key( item )
		local j = i - 1
		while j > 0 and key( list[j] ) > value do
			list[ j + 1 ] = list[j]
			j = j - 1
		end
		list[ j + 1 ] = item
	end
end



-- Priority queue of quantize.js: sorted ascending only when an item is taken.
local Queue = {}
Queue.__index = Queue

local function queue( key )
	return setmetatable({ items = {}, key = key, sorted = false }, Queue )
end

function Queue:push( item )
	self.items[ #self.items + 1 ] = item
	self.sorted = false
end

function Queue:pop()
	if not self.sorted then
		sort( self.items, self.key )
		self.sorted = true
	end
	return table.remove( self.items )
end

function Queue:size()
	return #self.items
end



--- Builds the histogram and the box enclosing every pixel.
-- @local
local function enclose( pixels )
	local histo = {}
	local r1, g1, b1 = SIDE, SIDE, SIDE
	local r2, g2, b2 = 0, 0, 0

	for i = 1, #pixels do
		local pixel = pixels[i]
		local r = floor( pixel[1] / MULT )
		local g = floor( pixel[2] / MULT )
		local b = floor( pixel[3] / MULT )
		local key = index( r, g, b )

		histo[ key ] = ( histo[ key ] or 0 ) + 1
		r1, r2 = math.min( r1, r ), math.max( r2, r )
		g1, g2 = math.min( g1, g ), math.max( g2, g )
		b1, b2 = math.min( b1, b ), math.max( b2, b )
	end

	return new( r1, r2, g1, g2, b1, b2, histo )
end



--- Splits a box near the median of its longest side.
-- @local
local function cut( box )
	if box:count() == 0 then return end
	if box:count() == 1 then return box:copy() end

	local rw = box.r2 - box.r1 + 1
	local gw = box.g2 - box.g1 + 1
	local bw = box.b2 - box.b1 + 1
	local widest = math.max( rw, gw, bw )
	local axis, second, third

	if widest == rw then
		axis, second, third = 'r', 'g', 'b'
	elseif widest == gw then
		axis, second, third = 'g', 'r', 'b'
	else
		axis, second, third = 'b', 'r', 'g'
	end

	local low, high = box[ axis .. '1' ], box[ axis .. '2' ]
	local histo, total, partial = box.histo, 0, {}
	local color = {}

	for i = low, high do
		color[ axis ] = i
		local sum = 0
		for j = box[ second .. '1' ], box[ second .. '2' ] do
			color[ second ] = j
			for k = box[ third .. '1' ], box[ third .. '2' ] do
				color[ third ] = k
				sum = sum + ( histo[ index( color.r, color.g, color.b ) ] or 0 )
			end
		end
		total = total + sum
		partial[i] = total
	end

	for i = low, high do
		if partial[i] > total / 2 then
			local left, right = i - low, high - i
			local at

			-- The cut moves from the median into the longer side.
			if left <= right then
				at = math.min( high - 1, floor( i + right / 2 ) )
			else
				at = math.max( low, floor( i - 1 - left / 2 ) )
			end

			-- Avoid boxes without any color.
			while ( partial[ at ] or 0 ) == 0 do
				at = at + 1
			end

			local above = total - partial[ at ]
			while above == 0 and ( partial[ at - 1 ] or 0 ) ~= 0 do
				at = at - 1
				above = total - partial[ at ]
			end

			local first, second_ = box:copy(), box:copy()
			first[ axis .. '2' ] = at
			second_[ axis .. '1' ] = at + 1
			return first, second_
		end
	end
end



--- Splits boxes until the queue reaches the target number of colors.
-- @local
local function iterate( boxes, target )
	local colors, iterations = 1, 0

	while iterations < MAX_ITERATIONS do
		local box = boxes:pop()

		if box:count() == 0 then
			boxes:push( box )
			iterations = iterations + 1
		else
			local first, second = cut( box )
			if not first then return end

			boxes:push( first )
			if second then
				boxes:push( second )
				colors = colors + 1
			end

			if colors >= target then return end
			iterations = iterations + 1
		end
	end
end



--- Reduces a list of pixels to a palette.
-- @tab pixels List of `{ r, g, b }` values (0-255).
-- @number maxColors Between 2 and 256.
-- @treturn table List of `{ r, g, b, population }`, largest `count * volume` first.
-- @usage local palette = VBox.quantize({ { 255, 0, 0 }, { 0, 0, 255 } }, 64 )
function VBox.quantize( pixels, maxColors )
	if #pixels == 0 or maxColors < 2 or maxColors > 256 then return {} end

	-- First pass: split the most populated boxes.
	local byCount = queue( function( box ) return box:count() end )
	byCount:push( enclose( pixels ) )
	iterate( byCount, FRACT_BY_POPULATION * maxColors )

	-- Second pass: split by population times volume.
	local bySize = queue( function( box ) return box:count() * box:volume() end )
	while byCount:size() > 0 do
		bySize:push( byCount:pop() )
	end
	iterate( bySize, maxColors - bySize:size() )

	local palette = {}
	while bySize:size() > 0 do
		local box = bySize:pop()
		local r, g, b = box:average()
		palette[ #palette + 1 ] = { r, g, b, population = box:count() }
	end

	return palette
end



return VBox
