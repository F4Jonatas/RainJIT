--- paleta.lua
-- Extracts color palettes from images read with WIC.
--
-- `vibrant()` reproduces Vibrant.js 1.0 by Jari Zwarts (credits of the original:
-- ColorThief by Lokesh Dhakar and the Palette library of Android), including
-- the behaviour that comes from its bugs, so both produce the same palette.
--
-- @module paleta
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License

local VBox = require( 'paleta.vbox' )
local Swatch = require( 'paleta.swatch' )
local wic = require( 'paleta.wic' )
local theme = require( 'paleta.theme' )
local wallpaper = require( 'paleta.wallpaper' )

-- Defaults of Vibrant.js.
local COLOR_COUNT = 64
local QUALITY = 5

-- The order is relevant: a swatch chosen by a role is not available to the next ones.
--    name,          lightness min/max,  saturation min/max
local ROLES = {
	{ 'Vibrant',      0.3,  0.7,   0.35, 1   },
	{ 'LightVibrant', 0.55, 1,     0.35, 1   },
	{ 'DarkVibrant',  0,    0.45,  0.35, 1   },
	{ 'Muted',        0.3,  0.7,   0,    0.4 },
	{ 'LightMuted',   0.55, 1,     0,    0.4 },
	{ 'DarkMuted',    0,    0.45,  0,    0.4 }
}

local M = {}

local meta = {}
meta.__index = meta



--- Reads one of every `step` pixels, skipping the transparent ones.
-- @local
local function sample( image, step, skipWhite )
	local buffer, pixels = image.buffer, {}

	for i = 0, image.count - 1, step do
		local offset = i * 4
		local b, g, r, a = buffer[ offset ], buffer[ offset + 1 ], buffer[ offset + 2 ], buffer[ offset + 3 ]

		if a >= 125 and not ( skipWhite and r > 250 and g > 250 and b > 250 ) then
			pixels[ #pixels + 1 ] = { r, g, b }
		end
	end

	return pixels
end



--- Assigns the palette swatches to the six roles.
--
-- Vibrant.js means to score each candidate by saturation, lightness and
-- population, but it divides the population by zero. Every score is infinite,
-- so the first swatch inside the ranges of a role is the one chosen.
-- @local
local function choose( palette )
	local chosen, used = {}, {}

	for _, role in ipairs( ROLES ) do
		local name, lmin, lmax, smin, smax = unpack( role )

		for _, swatch in ipairs( palette ) do
			local _, s, l = swatch:hsl()

			if not used[ swatch ] and s >= smin and s <= smax and l >= lmin and l <= lmax then
				chosen[ name ] = swatch
				used[ swatch ] = true
				break
			end
		end
	end

	-- A missing Vibrant or DarkVibrant is derived from the other one.
	if not chosen.Vibrant and chosen.DarkVibrant then
		local h, s = chosen.DarkVibrant:hsl()
		chosen.Vibrant = Swatch.fromHsl( h, s, 0.5 )
	end

	if not chosen.DarkVibrant and chosen.Vibrant then
		local h, s = chosen.Vibrant:hsl()
		chosen.DarkVibrant = Swatch.fromHsl( h, s, 0.26 )
	end

	return chosen
end



--- Extracts the vibrant palette.
--
-- A role without a suitable color is absent from the result.
-- Afterwards `self.swatches` holds the Swatch of each role and `self.palette`
-- every quantized color.
--
-- @number[opt=64] count Colors of the quantized palette (2-256).
-- @number[opt=5] quality Reads one of every `quality` pixels. 1 reads all and
-- is the highest quality; smaller values are treated as 1.
-- @treturn table `{ Vibrant = { r, g, b }, Muted = ..., ... }`
-- @usage
-- local image = paleta.load( 'C:\\photo.jpg' )
-- local colors = image:vibrant()
-- print( image.swatches.Vibrant:hex())
function meta:vibrant( count, quality )
	-- A step of zero would never leave the sampling loop.
	local step = math.max( 1, math.floor( quality or QUALITY ))
	local pixels = sample( self.data, step, true )

	self.palette = {}
	for i, color in ipairs( VBox.quantize( pixels, count or COLOR_COUNT )) do
		self.palette[i] = Swatch.new( color[1], color[2], color[3], color.population )
	end

	self.swatches = choose( self.palette )

	local result = {}
	for name, swatch in pairs( self.swatches ) do
		result[ name ] = { swatch:rgb() }
		self.colors[ name ] = result[ name ]
	end

	return result
end



--- Extracts the colors of a skin theme.
--
-- Uses the whole image and gives almost the same colors at any size.
--
-- @treturn table `Background1`, `Background2`, `Foreground1`, `Foreground2`,
-- `Light1` to `Light4`, `Dark1` to `Dark4`, `Average` and `Gray` as
-- `{ r, g, b }`, plus `Luminance` (0-1). See `paleta.theme`.
-- @usage local colors = paleta.load( 'C:\\photo.jpg' ):extract()
function meta:extract()
	local result = theme.build( self.data )

	for key, value in pairs( result ) do
		self.colors[ key ] = value
	end

	return result
end


--- Loads an image.
--
-- The palette depends on the size of the image that is read. Vibrant.js reads
-- the size in which the `img` element is shown, so pass that width to get the
-- colors of a web page.
--
-- @string filepath Image file path (UTF-8).
-- @number[opt] width Resize to this width. Alone, keeps the aspect ratio.
-- @number[opt] height Resize to this height.
-- @return[1] Object with `vibrant()` and `extract()`.
-- @treturn[2] nil
-- @treturn[2] string Error message.
-- @usage local image = paleta.load( 'C:\\photo.jpg', 525 )
function M.load( filepath, width, height )
	local image, err = wic.load( filepath, width, height )

	if not image then
		print( err )
		return nil, err
	end

	return setmetatable({ data = image, colors = {} }, meta )
end



--- Finds the image of the Windows wallpaper, ready to be given to `load()`.
--
-- @int[opt] monitor Monitor number, from 1, in the order of Windows.
-- @treturn[1] string Absolute path (UTF-8). The file may have no extension.
-- @treturn[2] nil
-- @treturn[2] string Error message.
-- @usage
-- local path = paleta.wallpaper()
-- if path then
-- 	local theme = paleta.load( path ):extract()
-- end
function M.wallpaper( monitor )
	return wallpaper.find( monitor )
end



--- Reads the accent color and the theme of Windows.
--
-- `paleta.system` is only loaded on the first call.
--
-- @treturn[1] table `Accent`, `Light1` to `Light3` and `Dark1` to `Dark3` as
-- `{ r, g, b }`, plus `AppsDark` and `SystemDark`.
-- @treturn[2] nil
-- @treturn[2] string Error message.
-- @usage
-- local colors = paleta.system()
-- if colors then
-- 	rain:var( 'ACCENT', table.concat( colors.Accent, ',' ))
-- end
function M.system()
	return require( 'paleta.system' ).read()
end



--- Releases WIC.
-- @usage paleta.close()
function M.close()
	wic.shutdown()
end



return M
