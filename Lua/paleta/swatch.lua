--- paleta/swatch.lua
-- A palette color and its population, modeled on the Swatch of Vibrant.js.
--
-- @classmod Swatch
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License

local floor, max, min = math.floor, math.max, math.min

local Swatch = {}
Swatch.__index = Swatch



--- Creates a swatch.
-- @number r Red (0-255).
-- @number g Green (0-255).
-- @number b Blue (0-255).
-- @number[opt=0] population Number of pixels with this color.
-- @treturn Swatch
-- @usage local swatch = Swatch.new( 255, 128, 0, 10 )
function Swatch.new( r, g, b, population )
	return setmetatable({
		floor( r ), floor( g ), floor( b ),
		population = population or 0
	}, Swatch )
end



--- Creates a swatch from HSL values.
-- @number h Hue (0-1).
-- @number s Saturation (0-1).
-- @number l Lightness (0-1).
-- @number[opt=0] population Number of pixels with this color.
-- @treturn Swatch
-- @usage local red = Swatch.fromHsl( 0, 1, 0.5 )
function Swatch.fromHsl( h, s, l, population )
	if s == 0 then
		return Swatch.new( l * 255, l * 255, l * 255, population )
	end

	local q = l < 0.5 and l * ( 1 + s ) or l + s - l * s
	local p = 2 * l - q

	local function channel( t )
		if t < 0 then t = t + 1 end
		if t > 1 then t = t - 1 end
		if t < 1 / 6 then return p + ( q - p ) * 6 * t end
		if t < 1 / 2 then return q end
		if t < 2 / 3 then return p + ( q - p ) * ( 2 / 3 - t ) * 6 end
		return p
	end

	return Swatch.new( channel( h + 1 / 3 ) * 255, channel( h ) * 255, channel( h - 1 / 3 ) * 255, population )
end



--- Color channels.
-- @treturn number red
-- @treturn number green
-- @treturn number blue
-- @usage local r, g, b = swatch:rgb()
function Swatch:rgb()
	return self[1], self[2], self[3]
end



--- Hexadecimal notation.
-- @treturn string `#rrggbb`
-- @usage print( swatch:hex()) --> #ff8000
function Swatch:hex()
	return string.format( '#%02x%02x%02x', self[1], self[2], self[3] )
end



--- HSL values.
-- @treturn number hue (0-1)
-- @treturn number saturation (0-1)
-- @treturn number lightness (0-1)
-- @usage local h, s, l = swatch:hsl()
function Swatch:hsl()
	local r, g, b = self[1] / 255, self[2] / 255, self[3] / 255
	local high, low = max( r, g, b ), min( r, g, b )
	local l = ( high + low ) / 2

	if high == low then
		return 0, 0, l
	end

	local d = high - low
	local s = l > 0.5 and d / ( 2 - high - low ) or d / ( high + low )
	local h

	if high == r then
		h = ( g - b ) / d + ( g < b and 6 or 0 )
	elseif high == g then
		h = ( b - r ) / d + 2
	else
		h = ( r - g ) / d + 4
	end

	return h / 6, s, l
end



local function yiq( swatch )
	return ( swatch[1] * 299 + swatch[2] * 587 + swatch[3] * 114 ) / 1000
end



--- Readable title color over this swatch.
-- @treturn string `#ffffff` or `#000000`
-- @usage rain:var( 'TITLE', swatch:titleColor())
function Swatch:titleColor()
	return yiq( self ) < 200 and '#ffffff' or '#000000'
end



--- Readable body text color over this swatch.
-- @treturn string `#ffffff` or `#000000`
-- @usage rain:var( 'TEXT', swatch:bodyColor())
function Swatch:bodyColor()
	return yiq( self ) < 150 and '#ffffff' or '#000000'
end



return Swatch
