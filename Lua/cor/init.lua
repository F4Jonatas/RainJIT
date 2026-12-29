--- Color conversion and calculation utilities.
-- The `cor.eyedropper` submodule picks a color from the screen.
--
-- RGB channels go from 0 to 255, hues from 0 to 360, saturation and value from
-- 0 to 1. The exceptions are `hsl2rgb`, which keeps its 0 to 100 scale, and
-- `rgb2hsl` / `fromhsl`, where the hue also goes from 0 to 1.
--
-- @module cor
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @release 1.3.0
-- @license GPL v2.0 License
-- @see https://forum.rainmeter.net/viewtopic.php?t=26402


--https://github.com/luapower/color/blob/master/color.lua
--https://github.com/EmmanuelOga/columns/blob/master/utils/color.lua
--[[
		Converts an HSL color value to RGB. Conversion formula
		adapted from http://en.wikipedia.org/wiki/HSL_color_space.
		Assumes h, s, and l are contained in the set [0, 1] and
		returns r, g, and b in the set [0, 255].

		@param   {number}  h       The hue
		@param   {number}  s       The saturation
		@param   {number}  l       The lightness
		@return  {Array}           The RGB representation
 ]]--
local function HSL2RGB( hue, saturation, lightness, alpha )
	if hue < 0 or hue > 360 then
		return 0, 0, 0, alpha
	end


	if saturation < 100 then
		saturation = tonumber( '0.' .. saturation ) or saturation
	elseif saturation == 100 then
		saturation = 1
	end

	if saturation < 0 or saturation > 1 then return "saturation error" end


	if lightness < 100 then
		lightness = tonumber( "0." .. lightness ) or lightness

	elseif lightness == 100 then
		lightness = 1
	end

	if lightness < 0 or lightness > 1 then return "lightness error" end


	local chroma = ( 1 - math.abs( 2 * lightness - 1 )) * saturation
	local h = hue / 60
	local x = ( 1 - math.abs( h % 2 - 1 )) * chroma
	local r, g, b = 0, 0, 0

	if h < 1 then r, g, b = chroma, x, 0
	elseif h < 2 then r, g, b = x, chroma, 0
	elseif h < 3 then r, g, b = 0, chroma, x
	elseif h < 4 then r, g, b = 0, x, chroma
	elseif h < 5 then r, g, b = x, 0, chroma
	else r, g, b = chroma, 0, x end

	local m = lightness - chroma / 2

	return
		r + m == 1 and 255 or tonumber( string.format( "%.0f", 255 * r + m / 100 )),
		g + m == 1 and 255 or tonumber( string.format( "%.0f", 255 * g + m / 100 )),
		b + m == 1 and 255 or tonumber( string.format( "%.0f", 255 * b + m / 100 )),
		alpha
end

local max, min, floor = math.max, math.min, math.floor


local function clamp( number, low, high )
	return max( low, min( high, number ))
end

local function round( number )
	return floor( number + 0.5 )
end



-- sRGB transfer curve, from a channel (0..255) to linear light (0..1)
local function curve( value )
	local v = value / 255
	return v <= 0.04045 and v / 12.92 or (( v + 0.055 ) / 1.055 ) ^ 2.4
end

local LINEAR = {}

for value = 0, 255 do
	LINEAR[ value ] = curve( value )
end

-- CIELAB companding and its inverse
local function pivot( t )
	return t > 216 / 24389 and t ^ ( 1 / 3 ) or ( 24389 / 27 * t + 16 ) / 116
end

local function unpivot( f )
	return f ^ 3 > 216 / 24389 and f ^ 3 or ( 116 * f - 16 ) * 27 / 24389
end



--- Convert HSV to RGB.
--
-- @param (number) hue - Degrees. Values outside 0..360 wrap around.
-- @param (number) saturation - 0 to 1.
-- @param (number) value - Brightness, 0 to 1.
-- @return (number, number, number) Red, green and blue, rounded.
--
-- @usage local r, g, b = cor.hsv2rgb( 120, 1, 1 ) -- 0, 255, 0
local function hsv2rgb( hue, saturation, value )
	local h = ( hue % 360 ) / 60
	local chroma = value * clamp( saturation, 0, 1 )
	local x = chroma * ( 1 - math.abs( h % 2 - 1 ))
	local m = value - chroma
	local r, g, b

	if     h < 1 then r, g, b = chroma, x, 0
	elseif h < 2 then r, g, b = x, chroma, 0
	elseif h < 3 then r, g, b = 0, chroma, x
	elseif h < 4 then r, g, b = 0, x, chroma
	elseif h < 5 then r, g, b = x, 0, chroma
	else              r, g, b = chroma, 0, x end

	return round(( r + m ) * 255 ), round(( g + m ) * 255 ), round(( b + m ) * 255 )
end



--- Convert RGB to HSV.
--
-- @param (number) r - Red, 0 to 255.
-- @param (number) g - Green, 0 to 255.
-- @param (number) b - Blue, 0 to 255.
-- @return (number, number, number) Hue (0 to 360), saturation and value (0 to 1).
--   Grays have hue 0.
--
-- @usage local h, s, v = cor.rgb2hsv( 0, 0, 255 ) -- 240, 1, 1
local function rgb2hsv( r, g, b )
	local high = math.max( r, g, b )
	local delta = high - math.min( r, g, b )
	local hue = 0

	if delta > 0 then
		if     high == r then hue = 60 * ((( g - b ) / delta ) % 6 )
		elseif high == g then hue = 60 * (( b - r ) / delta + 2 )
		else                  hue = 60 * (( r - g ) / delta + 4 ) end
	end

	return hue, high > 0 and delta / high or 0, high / 255
end



--- Format a color as a Rainmeter color string.
--
-- @param (number) r - Red, 0 to 255.
-- @param (number) g - Green, 0 to 255.
-- @param (number) b - Blue, 0 to 255.
-- @param (number) [alpha] - Alpha, 0 to 255.
-- @return (string) `"r,g,b"` or `"r,g,b,a"`, rounded.
--
-- @usage cor.rgb2str( 255, 127.6, 0 ) -- "255,128,0"
local function rgb2str( r, g, b, alpha )
	local text = round( r ) ..','.. round( g ) ..','.. round( b )

	if alpha then
		return text ..','.. round( alpha )
	end

	return text
end



--- Read a `"r,g,b"` color string. An alpha channel is ignored.
--
-- @param (string) text - Color string.
-- @return (number, number, number) Red, green and blue, or `nil` when the text
--   is not a decimal color.
--
-- @usage local r, g, b = cor.str2rgb( '145,109,250' )
local function str2rgb( text )
	local r, g, b = tostring( text ):match( '^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)' )

	if r then
		return tonumber( r ), tonumber( g ), tonumber( b )
	end
end



--- Blend two colors.
--
-- @param (table) from - `{ r, g, b }`.
-- @param (table) to - `{ r, g, b }`.
-- @param (number) amount - 0 gives `from`, 1 gives `to`.
-- @return (table) New `{ r, g, b }`, not rounded, so it can be blended again.
--
-- @usage local half = cor.mix({ 0, 0, 0 }, { 255, 255, 255 }, 0.5 )
local function mix( from, to, amount )
	return {
		from[1] + ( to[1] - from[1] ) * amount,
		from[2] + ( to[2] - from[2] ) * amount,
		from[3] + ( to[3] - from[3] ) * amount
	}
end



--- Perceived brightness of a color (Rec. 601 weights, the YIQ `Y`).
--
-- @param (number) r - Red, 0 to 255.
-- @param (number) g - Green, 0 to 255.
-- @param (number) b - Blue, 0 to 255.
-- @return (number) 0 (black) to 255 (white).
--
-- @usage local text = cor.luma( r, g, b ) < 150 and '#ffffff' or '#000000'
local function luma( r, g, b )
	return ( r * 299 + g * 587 + b * 114 ) / 1000
end



--- Same as `luma`, from 0 to 1. It is not the WCAG luminance: for contrast use
-- `relativeluminance`.
--
-- @param (number) r - Red, 0 to 255.
-- @param (number) g - Green, 0 to 255.
-- @param (number) b - Blue, 0 to 255.
-- @return (number) 0 (black) to 1 (white).
--
-- @usage local dark = cor.luminance( r, g, b ) < 0.5
local function luminance( r, g, b )
	return luma( r, g, b ) / 255
end



--- Shade of a color for its border: darker when the color is light and lighter
-- when it is dark, so it stands out and keeps the hue.
--
-- @param (number) r - Red, 0 to 255.
-- @param (number) g - Green, 0 to 255.
-- @param (number) b - Blue, 0 to 255.
-- @param (number) [amount=0.4] - 0 keeps the color, 1 gives black or white.
-- @return (number, number, number) Red, green and blue, rounded.
--
-- @usage local r, g, b = cor.outline( 250, 201, 109 ) -- 150, 121, 65
local function outline( r, g, b, amount )
	local target = luminance( r, g, b ) > 0.5 and 0 or 255
	amount = amount or 0.4

	return round( r + ( target - r ) * amount ),
		round( g + ( target - g ) * amount ),
		round( b + ( target - b ) * amount )
end



--- Darken a color that is brighter than a limit, keeping its hue.
-- Keeps text and icons readable on a light background.
--
-- @param (number) r - Red, 0 to 255.
-- @param (number) g - Green, 0 to 255.
-- @param (number) b - Blue, 0 to 255.
-- @param (number) maximum - Highest luminance allowed, 0 to 1.
-- @return (number, number, number) Red, green and blue, rounded.
--
-- @usage local r, g, b = cor.limit( 255, 255, 255, 0.75 ) -- 191, 191, 191
local function limit( r, g, b, maximum )
	local current = luminance( r, g, b )
	local factor = current > maximum and maximum / current or 1

	return round( r * factor ), round( g * factor ), round( b * factor )
end



--- Build a palette of evenly spaced hues, starting with the given color.
--
-- @param (number) r - Red, 0 to 255.
-- @param (number) g - Green, 0 to 255.
-- @param (number) b - Blue, 0 to 255.
-- @param (number) count - Number of colors.
-- @param (number) [minimum] - Lowest saturation and value of the generated
--   colors, so that grays and dark colors still give a visible palette.
-- @return (table) List of `{ r, g, b }`. The first one is the given color.
--
-- @usage local palette = cor.harmonies( 145, 109, 250, 5, 0.5 )
local function harmonies( r, g, b, count, minimum )
	local hue, saturation, value = rgb2hsv( r, g, b )
	local palette = {{ r, g, b }}

	saturation = math.max( saturation, minimum or 0 )
	value = math.max( value, minimum or 0 )

	for index = 1, count - 1 do
		palette[ index + 1 ] = { hsv2rgb( hue + index * 360 / count, saturation, value ) }
	end

	return palette
end



--- Hue and saturation of a point of a color wheel.
-- The wheel has red at the top, hues growing counterclockwise and white at the
-- center.
--
-- @param (number) dx - Horizontal distance from the center, positive to the right.
-- @param (number) dy - Vertical distance from the center, positive downwards.
-- @param (number) radius - Wheel radius.
-- @return (number, number) Hue (0 to 360) and saturation (0 to 1). Points
--   outside the wheel give saturation 1.
--
-- @usage local h, s = cor.wheel2hs( 0, -100, 100 ) -- 0, 1
local function wheel2hs( dx, dy, radius )
	local hue = math.deg( math.atan2( -dx, -dy )) % 360

	return hue, math.min( math.sqrt( dx * dx + dy * dy ) / radius, 1 )
end



--- Point of a color wheel for a hue and saturation. Inverse of `wheel2hs`.
--
-- @param (number) hue - Degrees.
-- @param (number) saturation - 0 to 1.
-- @param (number) radius - Wheel radius.
-- @return (number, number) Distance from the center, `dx` and `dy`.
--
-- @usage local dx, dy = cor.hs2wheel( 90, 1, 100 ) -- -100, 0
local function hs2wheel( hue, saturation, radius )
	local angle = math.rad( hue )
	local distance = saturation * radius

	return -math.sin( angle ) * distance, -math.cos( angle ) * distance
end



--- Battery or level color: the hue for a level.
--
-- @param (number) level - Current level.
-- @param (number) minimum - Level up to which the hue is 0 (red).
-- @param (number) maximum - Divisor of the rate: each unit above `minimum`
--   adds `hue / maximum` degrees.
-- @param (number) hue - Degrees of the rate.
-- @return (number) Hue, never negative.
--
-- @usage local h = cor.levelhue( 100, 20, 80, 130 ) -- 130, green
local function levelhue( level, minimum, maximum, hue )
	return max( 0, ( level - minimum ) * ( hue / maximum ))
end



--- Keep a color channel or alpha inside 0..255.
-- Easing functions may overshoot their target. Values in range are returned
-- unchanged (no rounding), and non numeric ones (variables, formulas) are
-- left for Rainmeter to resolve.
--
-- @param (number|string) value - Channel value.
-- @return (number|string) `0`, `255` or `value`.
--
-- @usage
-- cor.channel( -0.006 )  --> 0
-- cor.channel( 127.5 )   --> 127.5
local function channel( value )
	local number = tonumber( value )

	if number and number < 0 then
		return 0
	end

	if number and number > 255 then
		return 255
	end

	return value
end



-- Hex of 6 or 8 digits from a candidate of 3, 6 or 8, with or without `#`
local function hexDigits( value )
	local hex = value:match( '^%s*#?(%x+)%s*$' )

	if not hex then
		return nil
	end

	if #hex == 3 then
		return ( hex:gsub( '%x', '%0%0' ))
	end

	if #hex == 6 or #hex == 8 then
		return hex
	end

	return nil
end



--- Resolve a color into a string accepted by Rainmeter.
-- Accepts RGB(A) as numbers or as a string, Hex with 3, 6 or 8 digits and
-- `"transparent"`. Other strings, such as variables or formulas, are returned
-- unchanged.
--
-- @param (number|string) red - Red value, or a whole color string.
-- @param (number) [green] - Green value.
-- @param (number) [blue] - Blue value.
-- @param (number) [alpha] - Alpha value (0-255).
-- @return (string|nil) The color, or `nil` when the arguments are invalid.
--
-- @usage
-- cor.color( 255, 0, 0 )        --> "255,0,0"
-- cor.color( "f00" )            --> "ff0000"
-- cor.color( "transparent" )    --> "0,0,0,0"
local function color( red, green, blue, alpha )
	if green == nil and blue == nil and alpha == nil then
		-- `rain:option` turns a digits-only Hex color into a number
		if type( red ) == 'number' then
			red = ( '%06d' ):format( red )
		end

		if type( red ) ~= 'string' then
			return nil
		end

		if red:lower():match( '^%s*transparent%s*$' ) then
			return '0,0,0,0'
		end

		return hexDigits( red ) or red
	end


	if red == nil or green == nil or blue == nil then
		return nil
	end

	local result = channel( red ) ..','.. channel( green ) ..','.. channel( blue )
	return alpha and ( result ..','.. channel( alpha )) or result
end



--- Resolve a color into its numeric components.
-- Accepts the same arguments as `color()`.
--
-- @return (number|nil) red - `nil` when the color cannot be decomposed.
-- @return (number) green
-- @return (number) blue
-- @return (number|nil) alpha - `nil` when the color has no alpha.
--
-- @usage local r, g, b, a = cor.rgba( "ff000080" )
local function rgba( red, green, blue, alpha )
	local value = color( red, green, blue, alpha )

	if not value then
		return nil
	end

	if value:match( '^%x+$' ) and ( #value == 6 or #value == 8 ) then
		return
			tonumber( value:sub( 1, 2 ), 16 ),
			tonumber( value:sub( 3, 4 ), 16 ),
			tonumber( value:sub( 5, 6 ), 16 ),
			#value == 8 and tonumber( value:sub( 7, 8 ), 16 ) or nil
	end

	local r, g, b, a = value:match( '^%s*([%d%.]+)%s*,%s*([%d%.]+)%s*,%s*([%d%.]+)%s*,?%s*([%d%.]*)%s*$' )

	if not r then
		return nil
	end

	return tonumber( r ), tonumber( g ), tonumber( b ), tonumber( a )
end



--- Scale the alpha of a color, for fades.
--
-- @param (string|table) base - `"r,g,b"` or `{ r, g, b [, a] }`.
-- @param (number) opacity - 0 (invisible) to 1.
-- @param (number) [alpha] - Alpha at opacity 1. Default: the fourth value of a
--   table, or 255.
-- @param (number) [minimum] - Lowest resulting alpha, for areas that must
--   still receive the mouse.
-- @return (string) `"r,g,b,a"`, with the alpha rounded down.
--
-- @usage cor.fade( '0,0,0', 0.5, 170 ) -- "0,0,0,85"
local function fade( base, opacity, alpha, minimum )
	if type( base ) == 'table' then
		alpha = alpha or base[4]
		base = base[1] ..','.. base[2] ..','.. base[3]
	end

	local result = floor(( alpha or 255 ) * opacity )

	if minimum then
		result = max( minimum, result )
	end

	return base ..','.. result
end



--- Hexadecimal notation of a color.
--
-- @param (number) r - Red, 0 to 255, integer.
-- @param (number) g - Green.
-- @param (number) b - Blue.
-- @return (string) `#rrggbb`, lowercase.
--
-- @usage cor.rgb2hex( 255, 128, 0 ) -- "#ff8000"
local function rgb2hex( r, g, b )
	return string.format( '#%02x%02x%02x', r, g, b )
end



--- Color as the number `0xRRGGBBAA`.
--
-- @param (number) r - Red, 0 to 255, integer.
-- @param (number) g - Green.
-- @param (number) b - Blue.
-- @param (number) [alpha=255] - Alpha.
-- @return (number)
--
-- @usage cor.rgb2int( 255, 128, 0 ) -- 0xFF8000FF
local function rgb2int( r, g, b, alpha )
	return r * 0x1000000 + g * 0x10000 + b * 0x100 + ( alpha or 0xFF )
end



--- Convert RGB to HSL.
--
-- @param (number) r - Red, 0 to 255.
-- @param (number) g - Green.
-- @param (number) b - Blue.
-- @return (number, number, number) Hue, saturation and lightness, all from 0
--   to 1. The hue is not in degrees here.
--
-- @usage local h, s, l = cor.rgb2hsl( 255, 0, 0 ) -- 0, 1, 0.5
local function rgb2hsl( r, g, b )
	r, g, b = r / 255, g / 255, b / 255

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



--- Convert HSL to RGB, with hue, saturation and lightness from 0 to 1.
-- Unlike `hsl2rgb`, which keeps its own 0 to 100 scale, the result is not
-- rounded.
--
-- @param (number) h - Hue, 0 to 1.
-- @param (number) s - Saturation, 0 to 1.
-- @param (number) l - Lightness, 0 to 1.
-- @return (number, number, number) Red, green and blue, 0 to 255.
--
-- @usage local r, g, b = cor.fromhsl( 0, 1, 0.5 ) -- 255, 0, 0
local function fromhsl( h, s, l )
	if s == 0 then
		return l * 255, l * 255, l * 255
	end

	local q = l < 0.5 and l * ( 1 + s ) or l + s - l * s
	local p = 2 * l - q

	local function part( t )
		if t < 0 then t = t + 1 end
		if t > 1 then t = t - 1 end
		if t < 1 / 6 then return p + ( q - p ) * 6 * t end
		if t < 1 / 2 then return q end
		if t < 2 / 3 then return p + ( q - p ) * ( 2 / 3 - t ) * 6 end
		return p
	end

	return part( h + 1 / 3 ) * 255, part( h ) * 255, part( h - 1 / 3 ) * 255
end



--- Linear light of an sRGB channel.
--
-- @param (number) value - 0 to 255.
-- @return (number) 0 to 1.
--
-- @usage local light = cor.linear( 128 ) -- 0.2158...
local function linear( value )
	return LINEAR[ value ] or curve( value )
end



--- sRGB channel of a linear light value. Inverse of `linear`.
--
-- @param (number) value - 0 to 1, clamped.
-- @return (number) 0 to 255, rounded.
--
-- @usage local channel = cor.gamma( 0.2158 ) -- 128
local function gamma( value )
	local v = clamp( value, 0, 1 )
	v = v <= 0.0031308 and v * 12.92 or 1.055 * v ^ ( 1 / 2.4 ) - 0.055
	return round( v * 255 )
end



--- WCAG relative luminance of a color.
--
-- @param (number) r - Red, 0 to 255.
-- @param (number) g - Green.
-- @param (number) b - Blue.
-- @return (number) 0 (black) to 1 (white).
--
-- @usage local y = cor.relativeluminance( 255, 255, 255 ) -- 1
local function relativeluminance( r, g, b )
	return 0.2126729 * linear( r ) + 0.7151522 * linear( g ) + 0.0721750 * linear( b )
end



--- WCAG contrast ratio of two relative luminances.
--
-- @param (number) first - Relative luminance.
-- @param (number) second - Relative luminance.
-- @return (number) 1 (same) to 21 (black on white).
--
-- @usage local value = cor.ratio( 1, 0 ) -- 21
local function ratio( first, second )
	return ( max( first, second ) + 0.05 ) / ( min( first, second ) + 0.05 )
end



--- WCAG contrast ratio of two colors.
--
-- @param (table) first - `{ r, g, b }`.
-- @param (table) second - `{ r, g, b }`.
-- @return (number) 1 to 21. Body text needs 4.5 and titles 3.
--
-- @usage local readableText = cor.contrast( text, background ) >= 4.5
local function contrast( first, second )
	return ratio(
		relativeluminance( first[1], first[2], first[3] ),
		relativeluminance( second[1], second[2], second[3] ))
end



--- Mix a color with white or black until it reaches a contrast ratio.
--
-- @param (table) source - `{ r, g, b }`.
-- @param (table) background - `{ r, g, b }`.
-- @param (number) wanted - Contrast ratio.
-- @return (table) `source` itself when it is already readable, or else a new
--   `{ r, g, b }`.
--
-- @usage local text = cor.readable( accent, background, 4.5 )
local function readable( source, background, wanted )
	if contrast( source, background ) >= wanted then
		return source
	end

	local white, black = { 255, 255, 255 }, { 0, 0, 0 }
	local target = contrast( white, background ) >= contrast( black, background ) and white or black
	local low, high, result = 0, 1, target

	for _ = 1, 8 do
		local amount = ( low + high ) / 2
		local mixed = mix( source, target, amount )

		mixed[1], mixed[2], mixed[3] = round( mixed[1] ), round( mixed[2] ), round( mixed[3] )

		if contrast( mixed, background ) >= wanted then
			high, result = amount, mixed
		else
			low = amount
		end
	end

	return result
end



--- CIELAB lightness of a relative luminance.
--
-- @param (number) y - Relative luminance, 0 to 1.
-- @return (number) L*, 0 to 100.
--
-- @usage local L = cor.lightness( 1 ) -- 100
local function lightness( y )
	return 116 * pivot( y ) - 16
end



--- Relative luminance of a CIELAB lightness. Inverse of `lightness`.
--
-- @param (number) L - L*, 0 to 100.
-- @return (number) 0 to 1.
--
-- @usage local y = cor.fromlightness( 50 ) -- 0.184...
local function fromlightness( L )
	return unpivot(( L + 16 ) / 116 )
end



--- Convert RGB to CIELAB (D65).
--
-- @param (number) r - Red, 0 to 255.
-- @param (number) g - Green.
-- @param (number) b - Blue.
-- @return (number, number, number) L*, a* and b*.
--
-- @usage local L, a, b = cor.rgb2lab( 255, 0, 0 )
local function rgb2lab( r, g, b )
	local lr, lg, lb = linear( r ), linear( g ), linear( b )
	local x = pivot(( 0.4124564 * lr + 0.3575761 * lg + 0.1804375 * lb ) / 0.95047 )
	local y = pivot( 0.2126729 * lr + 0.7151522 * lg + 0.0721750 * lb )
	local z = pivot(( 0.0193339 * lr + 0.1191920 * lg + 0.9503041 * lb ) / 1.08883 )

	return 116 * y - 16, 500 * ( x - y ), 200 * ( y - z )
end



--- Color difference in CIELAB (CIE76).
--
-- @param (table) first - Table with `L`, `a` and `b`.
-- @param (table) second - Table with `L`, `a` and `b`.
-- @return (number) 0 for the same color.
--
-- @usage local distinct = cor.distance( first, second ) > 15
local function distance( first, second )
	return math.sqrt(( first.L - second.L ) ^ 2 + ( first.a - second.a ) ^ 2 + ( first.b - second.b ) ^ 2 )
end



--- Convert RGB to Oklab. Unlike CIELAB, it keeps the hue when the lightness
-- changes (blue does not turn purple).
--
-- @param (number) r - Red, 0 to 255.
-- @param (number) g - Green.
-- @param (number) b - Blue.
-- @return (number, number, number) L, a and b.
--
-- @usage local L, a, b = cor.rgb2oklab( 0, 0, 255 )
local function rgb2oklab( r, g, b )
	r, g, b = linear( r ), linear( g ), linear( b )

	local l = ( 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b ) ^ ( 1 / 3 )
	local m = ( 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b ) ^ ( 1 / 3 )
	local s = ( 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b ) ^ ( 1 / 3 )

	return 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
end



--- Color with a CIELAB lightness and an Oklab hue and chroma.
-- The chroma is reduced until the color exists in sRGB.
--
-- @param (table) hue - Oklab `{ a, b }`.
-- @param (number) L - CIELAB L*, 0 to 100.
-- @return (number, number, number) Red, green and blue, rounded.
--
-- @usage local _, a, b = cor.rgb2oklab( 0, 0, 255 )
-- local r, g, blue = cor.tone({ a, b }, 90 ) -- light blue
local function tone( hue, L )
	-- Oklab lightness of the gray with the same luminance
	local base = fromlightness( L ) ^ ( 1 / 3 )

	for step = 20, 0, -1 do
		local a, b = hue[1] * step / 20, hue[2] * step / 20
		local l = ( base + 0.3963377774 * a + 0.2158037573 * b ) ^ 3
		local m = ( base - 0.1055613458 * a - 0.0638541728 * b ) ^ 3
		local s = ( base - 0.0894841775 * a - 1.2914855480 * b ) ^ 3

		local r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
		local g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
		local blue = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s

		if step == 0 or ( r >= -0.001 and r <= 1.001 and g >= -0.001 and g <= 1.001 and blue >= -0.001 and blue <= 1.001 ) then
			return gamma( r ), gamma( g ), gamma( blue )
		end
	end
end



-- exports
return {
	levelhue          = levelhue,
	channel           = channel,
	color             = color,
	rgba              = rgba,
	fade              = fade,
	rgb2hex           = rgb2hex,
	rgb2int           = rgb2int,
	rgb2hsl           = rgb2hsl,
	fromhsl           = fromhsl,
	luma              = luma,
	linear            = linear,
	gamma             = gamma,
	relativeluminance = relativeluminance,
	ratio             = ratio,
	contrast          = contrast,
	readable          = readable,
	lightness         = lightness,
	fromlightness     = fromlightness,
	rgb2lab           = rgb2lab,
	distance          = distance,
	rgb2oklab         = rgb2oklab,
	tone              = tone,

	hsl2rgb   = HSL2RGB,
	hsv2rgb   = hsv2rgb,
	rgb2hsv   = rgb2hsv,
	rgb2str   = rgb2str,
	str2rgb   = str2rgb,
	mix       = mix,
	luminance = luminance,
	outline   = outline,
	limit     = limit,
	harmonies = harmonies,
	wheel2hs  = wheel2hs,
	hs2wheel  = hs2wheel
}
