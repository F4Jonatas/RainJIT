--- Paleta skin: shows the colors that the `paleta` module extracts from images.
--
-- Each row has one image, its `vibrant()` colors below it and its `extract()`
-- colors at the side. The last row has the accent color of Windows. Hovering a
-- meter shows the name and value of its color.
--
-- @script Paleta
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License

local meter   = require( 'meter' )
local paleta  = require( 'paleta' )
local tooltip = require( 'tooltip' )
local glass   = require( 'glass' )

local IMAGES = 4
local ROLES = { 'Vibrant', 'Muted', 'DarkVibrant', 'DarkMuted', 'LightVibrant', 'LightMuted' }
local SYSTEM = { 'Light1', 'Light2', 'Light3', 'Accent', 'Dark3', 'Dark2', 'Dark1' }
local EMPTY = '255,255,255,18'

-- `tips[ meterName ] = { title, text, border }`
local tips = {}
local active, owner



glass( rain.hwnd, { effect = 'transparent', corners = 'round' })


--- Destroys the tooltip on screen.
-- @local
local function dismiss()
	if active then
		active:destroy()
		active, owner = nil, nil
	end
end



--- Mouse event of the meters.
-- @local
local function hover( self, event )
	if event.type == 'over' then
		dismiss()

		local tip = tips[ self.name ]
		active = tooltip( tip.text, {
			title           = tip.title,
			borderColor     = tip.border,
			borderWidth     = 2,
			backgroundColor = 0x000000B0,
			backdrop        = 'acrylic',
			backdropCorner  = 'round',
			dark            = true,
			fadeDuration    = 150
		})
		owner = self.name

	elseif owner == self.name then
		dismiss()
	end
end



--- Gives a meter its tooltip.
-- @string name Meter name.
-- @string title Title of the tooltip.
-- @string text Body of the tooltip.
-- @number[opt=0x606060FF] border Border color, `0xRRGGBBAA`.
-- @treturn table Meter.
-- @local
local function describe( name, title, text, border )
	tips[ name ] = {
		title = title, text = text, border = border or 0x606060FF }

	local object = meter( name )
	object:event( 'over leave', hover )
	return object
end



--- Paints a meter with a color and describes it.
-- @string name Meter name.
-- @string title Color name.
-- @tparam[opt] table color `{ r, g, b }`, or nil when there is no color.
-- @string[opt] note Extra line of the tooltip.
-- @local
local function paint( name, title, color, note )
	if not color then
		describe( name, title, 'No color of the image fits this role' ):option( 'solidColor', EMPTY )
		return
	end

	local r, g, b = color[1], color[2], color[3]
	local text = string.format( '#%02X%02X%02X\nRGB %d, %d, %d', r, g, b, r, g, b )
	if note then
		text = text ..'\n'.. note
	end

	describe( name, title, text, r * 0x1000000 + g * 0x10000 + b * 0x100 + 0xFF )
		:option( 'solidColor', r ..','.. g ..','.. b )
end



--- WCAG contrast ratio between two colors.
-- @local
local function contrast( first, second )
	local function luminance( color )
		local total = 0
		for i, weight in ipairs({ 0.2126, 0.7152, 0.0722 }) do
			local v = color[i] / 255
			total = total + weight * ( v <= 0.04045 and v / 12.92 or (( v + 0.055 ) / 1.055 ) ^ 2.4 )
		end
		return total
	end

	local a, b = luminance( first ), luminance( second )
	return ( math.max( a, b ) + 0.05 ) / ( math.min( a, b ) + 0.05 )
end



--- Fills the row of one image.
-- @local
local function row( index, width )
	local prefix = 'r'.. index ..'-'
	local file = meter( 'r'.. index ..'-image' ):image()
	local image, err = paleta.load( file, width )

	if not image then
		describe( prefix ..'image', file, tostring( err ))
		return
	end

	image:vibrant()
	local theme = image:extract()

	describe( prefix ..'image', file, string.format( 'Read at %dx%d\nLuminance %.3f',
		image.data.width, image.data.height, theme.Luminance ))

	for _, role in ipairs( ROLES ) do
		local swatch = image.swatches[ role ]
		paint( prefix .. role:lower(), role, swatch and { swatch:rgb() },
			swatch and 'Population '.. swatch.population )
	end

	for i = 1, 2 do
		local name = prefix ..'background'.. i
		local background = theme[ 'Background'.. i ]
		paint( name, 'Background'.. i, background )

		for j = 1, 2 do
			local foreground = theme[ 'Foreground'.. j ]
			paint( name ..'-foreground'.. j, 'Foreground'.. j, foreground,
				string.format( 'Contrast %.1f:1 on Background%d', contrast( foreground, background ), i ))
		end
	end

	-- The luminance square has no tooltip of its own: the average shows both.
	paint( prefix ..'average', 'Average', theme.Average,
		string.format( 'Luminance %.3f  #%02X%02X%02X', theme.Luminance, unpack( theme.Gray )))
	meter( prefix ..'luminance' ):option( 'solidColor', table.concat( theme.Gray, ',' ))

	for i = 1, 4 do
		paint( prefix ..'light'.. i, 'Light'.. i, theme[ 'Light'.. i ])
		paint( prefix ..'dark'.. i, 'Dark'.. i, theme[ 'Dark'.. i ])
	end
end



--- Fills the row of the accent color of Windows.
-- @local
local function accent()
	local colors, err = paleta.system()

	if not colors then
		describe( 'sys-accent', 'Accent', err )
		return
	end

	local note = string.format( 'Apps: %s\nTaskbar: %s',
		colors.AppsDark and 'dark' or 'light', colors.SystemDark and 'dark' or 'light' )

	for _, name in ipairs( SYSTEM ) do
		paint( 'sys-'.. name:lower(), name, colors[ name ], note )
	end
end



function rain:init()
	local width = tonumber( rain:var( 'VIBRANT_WIDTH' )) or 0

	for index = 1, IMAGES do
		row( index, width > 0 and width or nil )
	end

	-- The images are not read again.
	paleta.close()

	accent()

	rain:bang( '!updateMeter', '*' )
	rain:bang( '!redraw' )
end



function rain:finalize()
	dismiss()
end
