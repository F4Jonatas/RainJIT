--- paleta/swatch.lua
-- A palette color and its population, modeled on the Swatch of Vibrant.js.
--
-- @classmod Swatch
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License

local cor = require( 'cor' )

local floor = math.floor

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
	local r, g, b = cor.fromhsl( h, s, l )
	return Swatch.new( r, g, b, population )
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
	return cor.rgb2hex( self[1], self[2], self[3] )
end


--- HSL values.
-- @treturn number hue (0-1)
-- @treturn number saturation (0-1)
-- @treturn number lightness (0-1)
-- @usage local h, s, l = swatch:hsl()
function Swatch:hsl()
	return cor.rgb2hsl( self[1], self[2], self[3] )
end


--- Readable title color over this swatch.
-- @treturn string `#ffffff` or `#000000`
-- @usage rain:var( 'TITLE', swatch:titleColor())
function Swatch:titleColor()
	return cor.luma( self[1], self[2], self[3] ) < 200 and '#ffffff' or '#000000'
end



--- Readable body text color over this swatch.
-- @treturn string `#ffffff` or `#000000`
-- @usage rain:var( 'TEXT', swatch:bodyColor())
function Swatch:bodyColor()
	return cor.luma( self[1], self[2], self[3] ) < 150 and '#ffffff' or '#000000'
end



return Swatch
