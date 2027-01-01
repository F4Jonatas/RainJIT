--- Paleta skin: shows the colors that the `paleta` module extracts from images.
--
-- Each row has one image, its `vibrant()` colors below it and its `extract()`
-- colors at the side. The last row has the accent color of Windows. Hovering a
-- meter shows the name of its color and its value in each format of `cor`.
--
-- @script Paleta
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License

local meter   = require( 'meter' )
local paleta  = require( 'paleta' )
local tooltip = require( 'tooltip' )
local glass   = require( 'glass' )
local cor     = require( 'cor' )

local IMAGES = 4
local ROLES = { 'Vibrant', 'Muted', 'DarkVibrant', 'DarkMuted', 'LightVibrant', 'LightMuted' }
local SYSTEM = { 'Light1', 'Light2', 'Light3', 'Accent', 'Dark3', 'Dark2', 'Dark1' }
local EMPTY = '255,255,255,18'

-- `tips[ meterName ] = { title, text, border }`
local tips = {}
local active, owner

-- `parents[ meterName ]` is the meter under it, `hovered` the ones under the mouse.
local parents, hovered = {}, {}



glass( rain.hwnd, { effect = 'transparent', corners = 'round' })


--- Destroys the tooltip on screen.
-- @local
local function dismiss()
	if active then
		active:destroy()
		active, owner = nil, nil
	end
end



--- Shows the tooltip of a meter.
-- @local
local function show( name )
	dismiss()

	local tip = tips[ name ]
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
	owner = name
end



--- Mouse event of the meters.
-- @local
local function hover( self, event )
	local name = self.name
	hovered[ name ] = event.type == 'over'

	if event.type == 'over' then
		show( name )

	elseif owner == name then
		dismiss()

		-- The meter under it may get no new `over`, as the mouse never left it.
		if hovered[ parents[ name ]] then
			show( parents[ name ])
		end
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



--- Describes a meter that has no color to show.
-- @string name Meter name.
-- @string title Title of the tooltip.
-- @string message Why there is no color.
-- @local
local function blank( name, title, message )
	describe( name, title, message ):option( 'solidColor', EMPTY )
end



--- Rounds to a number of decimals given as `10 ^ decimals`, never to `-0`.
-- @local
local function round( value, scale )
	return math.floor( value * scale + 0.5 ) / scale
end



--- A color in each format of `cor`, as a Markdown table.
-- @local
local function formats( r, g, b )
	local h, s, l = cor.rgb2hsl( r, g, b )
	local hue, saturation, value = cor.rgb2hsv( r, g, b )
	local L, a, b2 = cor.rgb2lab( r, g, b )
	local okL, okA, okB = cor.rgb2oklab( r, g, b )

	return table.concat({
		'|:--|:--|',
		'| HEX | '.. cor.rgb2hex( r, g, b ):upper() ..' |',
		'| RGB | '.. cor.rgb2str( r, g, b ) ..' |',
		string.format( '| HSL | %.0f°, %.0f%%, %.0f%% |', h * 360, s * 100, l * 100 ),
		string.format( '| HSV | %.0f°, %.0f%%, %.0f%% |', hue, saturation * 100, value * 100 ),
		string.format( '| Lab | %d, %d, %d |', round( L, 1 ), round( a, 1 ), round( b2, 1 )),
		string.format( '| Oklab | %.3f, %.3f, %.3f |', round( okL, 1000 ), round( okA, 1000 ), round( okB, 1000 )),
		string.format( '| RGBA | 0x%08X |', cor.rgb2int( r, g, b ))
	}, '\n' )
end



--- Paints a meter with a color and describes it.
-- @string name Meter name.
-- @string title Color name.
-- @tparam[opt] table color `{ r, g, b }`, or nil when there is no color.
-- @string[opt] note Extra line of the tooltip.
-- @local
local function paint( name, title, color, note )
	if not color then
		blank( name, title, 'No color of the image fits this role' )
		return
	end

	local r, g, b = color[1], color[2], color[3]
	local text = formats( r, g, b )
	if note then
		text = text ..'\n'.. note
	end

	describe( name, title, text, cor.rgb2int( r, g, b ))
		:option( 'solidColor', cor.rgb2str( r, g, b ))
end



--- Fills the row of one image.
-- @local
local function row( index, width )
	local prefix = 'r'.. index ..'-'
	local file = meter( 'r'.. index ..'-image' ):image()
	local title = tooltip.escape( file:match( '[^\\/]+$' ) or file )
	local image, err = paleta.load( file, width )

	if not image then
		blank( prefix ..'image', title, tooltip.escape( tostring( err )))
		return
	end

	image:vibrant()
	local theme = image:extract()

	describe( prefix ..'image', title, string.format( 'Read at %dx%d\nLuminance %.3f',
		image.data.width, image.data.height, theme.Luminance ))

	for _, role in ipairs( ROLES ) do
		local swatch = image.swatches[ role ]
		local note

		-- A color derived from another role has no pixels of its own.
		if swatch then
			note = swatch.population > 0 and 'Population '.. swatch.population
				or 'Derived color, not in the image'
		end

		paint( prefix .. role:lower(), role, swatch and { swatch:rgb() }, note )
	end

	for i = 1, 2 do
		local name = prefix ..'background'.. i
		local background = theme[ 'Background'.. i ]
		paint( name, 'Background'.. i, background )

		for j = 1, 2 do
			local foreground = theme[ 'Foreground'.. j ]
			parents[ name ..'-foreground'.. j ] = name
			paint( name ..'-foreground'.. j, 'Foreground'.. j, foreground,
				string.format( 'Contrast %.1f:1 on Background%d', cor.contrast( foreground, background ), i ))
		end
	end

	-- The luminance square has no tooltip of its own: the average shows both.
	paint( prefix ..'average', 'Average', theme.Average,
		string.format( 'Luminance %.3f  %s', theme.Luminance, cor.rgb2hex( unpack( theme.Gray )):upper()))
	meter( prefix ..'luminance' ):option( 'solidColor', cor.rgb2str( unpack( theme.Gray )))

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
		blank( 'sys-accent', 'Accent', tooltip.escape( err ))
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

	rain:bang( 'updateMeter', '*' )
	rain:bang( 'redraw' )
end



function rain:finalize()
	dismiss()
end
