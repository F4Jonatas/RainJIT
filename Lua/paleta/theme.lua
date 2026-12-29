--- paleta/theme.lua
-- Builds the colors of a skin theme from an image.
--
-- The names follow the Chameleon plugin, the calculations follow ideas popular
-- in Android libraries (Palette and Material), written from the public formulas:
--
-- * text colors are guaranteed by the WCAG contrast ratio;
-- * lightness and color difference are measured in CIELAB, which follows what
--   the eye perceives, and tones are generated in Oklab, which keeps the hue;
-- * averages are computed in linear light;
-- * the light and dark colors are tones of the most expressive color.
--
-- @submodule paleta
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License

local ffi = require( 'ffi' )
local VBox = require( 'paleta.vbox' )
local cor = require( 'cor' )

local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt

-- Area of the thumbnail and size of the palette, as in the Android Palette.
local AREA = 112 * 112
local COLORS = 16

-- WCAG contrast ratios for body text and for titles.
local TEXT_RATIO = 4.5
local TITLE_RATIO = 3

-- Smallest CIELAB distances between colors that must look different.
local FOREGROUND_DISTANCE = 15
local BACKGROUND_DISTANCE = 10

-- Lightness (L*) of each tone, from Light1 to Light4 and from Dark1 to Dark4.
local LIGHT_TONES = { 95, 87, 79, 70 }
local DARK_TONES = { 10, 18, 27, 36 }



-- Table of `cor.linear`, as the thumbnail reads it for every pixel of the image
local linear = ffi.new( 'double[256]' )
for i = 0, 255 do
	linear[i] = cor.linear( i )
end



--- A color with its relative luminance, CIELAB coordinates and Oklab hue.
-- @local
local function color( r, g, b )
	local L, ca, cb = cor.rgb2lab( r, g, b )
	local _, oa, ob = cor.rgb2oklab( r, g, b )

	return { r, g, b, luminance = cor.relativeluminance( r, g, b ), L = L, a = ca, b = cb,
		chroma = sqrt( ca * ca + cb * cb ), hue = { oa, ob } }
end



--- Color with the lightness `L` (L*) and the Oklab hue and chroma `hue`.
-- @local
local function tone( hue, L )
	return color( cor.tone( hue, L ))
end


local function ratio( a, b )
	return cor.ratio( a.luminance, b.luminance )
end



--- Mixes a color with white or black until it reaches a contrast ratio.
-- @local
local function readable( source, background, wanted )
	local result = cor.readable( source, background, wanted )

	-- the same object is kept when it was already readable
	return result == source and source or color( result[1], result[2], result[3] )
end


--- Shrinks the image by averaging areas in linear light.
-- @treturn table list of `{ r, g, b, edge }`
-- @treturn number width of the thumbnail
-- @local
local function thumbnail( image )
	local buffer, width, height = image.buffer, image.width, image.height
	local scale = min( 1, sqrt( AREA / ( width * height )))
	local w, h = max( 1, floor( width * scale + 0.5 )), max( 1, floor( height * scale + 0.5 ))
	local pixels = {}

	for ty = 0, h - 1 do
		local top, bottom = floor( ty * height / h ), floor(( ty + 1 ) * height / h ) - 1

		for tx = 0, w - 1 do
			local left, right = floor( tx * width / w ), floor(( tx + 1 ) * width / w ) - 1
			local r, g, b, weight = 0, 0, 0, 0

			for y = top, bottom do
				for x = left, right do
					local at = ( y * width + x ) * 4
					local alpha = buffer[ at + 3 ]
					r = r + linear[ buffer[ at + 2 ]] * alpha
					g = g + linear[ buffer[ at + 1 ]] * alpha
					b = b + linear[ buffer[ at ]] * alpha
					weight = weight + alpha
				end
			end

			-- Mostly transparent areas are ignored.
			if weight >= 125 * ( bottom - top + 1 ) * ( right - left + 1 ) then
				pixels[ #pixels + 1 ] = {
					cor.gamma( r / weight ), cor.gamma( g / weight ), cor.gamma( b / weight ),
					edge = tx == 0 or ty == 0 or tx == w - 1 or ty == h - 1
				}
			end
		end
	end

	return pixels
end



--- Palette of the thumbnail. Each color knows how much of the image and of its
-- border it covers.
-- @local
local function palette( pixels )
	local colors = {}
	for _, box in ipairs( VBox.quantize( pixels, COLORS )) do
		if box.population > 0 then
			local item = color( box[1], box[2], box[3] )
			item.count, item.border = 0, 0
			colors[ #colors + 1 ] = item
		end
	end

	local borders = 0
	for _, pixel in ipairs( pixels ) do
		local sample = color( pixel[1], pixel[2], pixel[3] )
		local nearest, best = nil, math.huge

		for _, item in ipairs( colors ) do
			local d = cor.distance( sample, item )
			if d < best then nearest, best = item, d end
		end

		nearest.count = nearest.count + 1
		if pixel.edge then
			nearest.border = nearest.border + 1
			borders = borders + 1
		end
	end

	for _, item in ipairs( colors ) do
		item.share = item.count / #pixels
		item.edge = item.border / max( 1, borders )
	end

	return colors
end



local function best( colors, score )
	local chosen, top = nil, -math.huge
	for _, item in ipairs( colors ) do
		local value = score( item )
		if value and value > top then chosen, top = item, value end
	end
	return chosen
end



--- Oklab hue and chroma of the most expressive color of the image.
--
-- The pixels are grouped by hue and weighted by chroma, as the Material color
-- score does, so small changes in the image do not change the result.
-- Returns a gray for an image without color.
-- @local
local function expressive( pixels )
	local slices = {}
	for i = 0, 35 do slices[i] = { a = 0, b = 0, weight = 0 } end

	for _, pixel in ipairs( pixels ) do
		local _, a, b = cor.rgb2oklab( pixel[1], pixel[2], pixel[3] )
		local chroma = sqrt( a * a + b * b )

		if chroma > 0.03 then
			local slice = slices[ floor(( math.atan2( b, a ) / math.pi + 1 ) * 18 ) % 36 ]
			slice.a, slice.b, slice.weight = slice.a + a * chroma, slice.b + b * chroma, slice.weight + chroma
		end
	end

	local result, top = { 0, 0 }, 0
	for center = 0, 35 do
		local a, b, weight = 0, 0, 0
		for offset = -2, 2 do
			local slice = slices[( center + offset ) % 36 ]
			a, b, weight = a + slice.a, b + slice.b, weight + slice.weight
		end
		if weight > top then
			result, top = { a / weight, b / weight }, weight
		end
	end

	return result
end


--- Text color over `background`: a palette color with enough contrast, or else
-- the most contrasting one mixed until it is readable.
-- @local
local function foreground( colors, background, wanted, other )
	local function allowed( item )
		return item ~= background and ( not other or cor.distance( item, other ) >= FOREGROUND_DISTANCE )
	end

	-- Weights of the Android Palette, with contrast in the place of lightness.
	local chosen = best( colors, function( item )
		if allowed( item ) and ratio( item, background ) >= wanted then
			return 0.24 * min( 1, item.chroma / 100 ) + 0.52 * ( ratio( item, background ) - 1 ) / 20 + 0.24 * item.share
		end
	end )
	if chosen then return chosen end

	chosen = best( colors, function( item )
		if allowed( item ) then return ratio( item, background ) end
	end )

	return readable( chosen or other or background, background, wanted )
end



local M = {}



--- Extracts the theme colors.
--
-- `Luminance` is the mean perceived lightness of the image (L*), from 0 (black)
-- to 1 (white), with 0.5 as the middle gray of the eye. `Gray` is the gray with
-- that lightness.
--
-- @tab image `{ buffer, width, height }` with BGRA pixels in sRGB.
-- @treturn table Named `{ r, g, b }` colors plus `Luminance`.
-- @usage local colors = theme.build( wic.load( 'C:\\photo.jpg' ))
function M.build( image )
	local pixels = thumbnail( image )

	-- A fully transparent image has no colors: a neutral theme is returned.
	if #pixels == 0 then
		pixels = { { 30, 30, 30, edge = true } }
	end

	local lr, lg, lb, lightness = 0, 0, 0, 0
	for _, pixel in ipairs( pixels ) do
		local r, g, b = linear[ pixel[1] ], linear[ pixel[2] ], linear[ pixel[3] ]
		lr, lg, lb = lr + r, lg + g, lb + b
		lightness = lightness + cor.lightness( cor.relativeluminance( pixel[1], pixel[2], pixel[3] ))
	end

	local colors = palette( pixels )

	-- The dominant color, favoring the borders, where backgrounds usually are.
	local background = best( colors, function( item ) return item.share + item.edge end )
	local first = foreground( colors, background, TEXT_RATIO )
	local second = foreground( colors, background, TITLE_RATIO, first )

	local alternative = best( colors, function( item )
		if item ~= background and item ~= first and item ~= second
			and cor.distance( item, background ) >= BACKGROUND_DISTANCE
			and ratio( first, item ) >= TITLE_RATIO and ratio( second, item ) >= TITLE_RATIO then
			return item.share + item.edge
		end
	end )
	-- Without a readable second color, the background changes its tone a little.
	if not alternative then
		local shift = background.L < 50 and 10 or -10
		alternative = tone( background.hue, background.L + shift )
		if ratio( first, alternative ) < TITLE_RATIO then
			alternative = tone( background.hue, background.L - shift )
		end
	end

	local seed = expressive( pixels )

	local result = {
		Background1 = background,
		Background2 = alternative,
		Foreground1 = first,
		Foreground2 = second,
		Average = { cor.gamma( lr / #pixels ), cor.gamma( lg / #pixels ), cor.gamma( lb / #pixels ) }
	}
	for i = 1, 4 do
		result[ 'Light' .. i ] = tone( seed, LIGHT_TONES[i] )
		result[ 'Dark' .. i ] = tone( seed, DARK_TONES[i] )
	end

	for name, item in pairs( result ) do
		result[ name ] = { item[1], item[2], item[3] }
	end

	-- The luminance as a number and as the gray with that lightness.
	local mean = lightness / #pixels
	local gray = cor.gamma( cor.fromlightness( mean ))
	result.Luminance = mean / 100
	result.Gray = { gray, gray, gray }

	return result
end



return M
