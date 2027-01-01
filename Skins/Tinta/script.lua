--- Tinta color picker.
-- Handles the color wheel, the brightness and opacity sliders, the swatches,
-- the eyedropper and the tooltips of the skin. All color math lives in the `cor`
-- module and the animations are made by `meter.animate`.
--
-- @script tinta
-- @author F4Jonatas
-- @license GPL v2.0 License


local cor        = require( 'cor' )
local eyedropper = require( 'cor.eyedropper' )
local depot      = require( 'depot' )
local glass      = require( 'glass' )
local hotkey     = require( 'hotkey' )
local meter      = require( 'meter' )
local animate    = require( 'meter.animate' )
local timer      = require( 'timer' )
local tooltip    = require( 'tooltip' )


local dp = depot()
local useGlass = dp:get( 'glass', true )

if useGlass then
	glass( rain.hwnd, {
		effect  = 'mica',
		dark    = glass.isDark(),
		corners = 'round',
	})
end




local WIDTH      = rain:var( 'WIDTH' )
local WHEEL_X    = rain:var( 'WHEEL_X' )
local WHEEL_Y    = rain:var( 'WHEEL_Y' )
local WHEEL_R    = rain:var( 'WHEEL_R' )
local SLIDER_X   = rain:var( 'SLIDER_X' )
local SLIDER_W   = rain:var( 'SLIDER_W' )

--- Half of the size of the selector and of the slider knob meters.
local SELECTOR_HALF, KNOB_HALF = 16, 12

--- Lowest contrast of text and icons against the background, and the gray
-- close to what the glass shows with each app theme.
local CONTRAST = 3
local DARK = glass.isDark()
local BACKGROUND = DARK and { 32, 32, 32 } or { 243, 243, 243 }

--- Look of the tooltips.
local TOOLTIP = {
	backdrop        = 'acrylic',
	backdropCorner  = 'round',
	backgroundColor = DARK and 0x20202080 or 0xF3F3F3B0,
	textColor       = DARK and 0xFFFFFFFF or 0x1A1A1AFF,
	dark            = DARK,
	fontSize        = 9,
	fadeDuration    = 150
}

--- How the hint shows: on hover, while dragging and after a copy.
local HOVER  = { delay = 400, timeout = false, hideOnClick = true }
local LIVE   = { delay = 0, timeout = false, hideOnClick = false }
local COPIED = { delay = 0, timeout = 1200, hideOnClick = true }

--- Lowest brightness of the swatches, so their hues are never lost.
local SWATCH_FLOOR = 0.25



local hue, saturation, value = cor.rgb2hsv( cor.str2rgb( rain:var( 'COLOR' )))

--- Opacity, 0 to 1. `COLOR` carries it only when it is not opaque.
local alpha = ( tonumber( tostring( rain:var( 'COLOR' )):match( '^[^,]*,[^,]*,[^,]*,%s*(%d+)' )) or 255 ) / 255

--- Choice made on the wheel, applied when the mouse button is released.
local pending

--- Part being dragged: `'wheel'`, `'slider'`, `'alpha'` or `nil`.
local drag

--- Mouse listener of a drag, and what it saw last: `x`, `y` and `released`.
local listener
local mouse = {}

--- Hue and saturation of each swatch. Their brightness follows the slider.
local tones

--- The hint is a short text. The card holds the codes of the color of
-- `cardItem` and takes the mouse, so they can be copied.
local hint, card, cardItem

--- What each link of the card copies, by its address.
local copies = {}

--- Meter whose tooltip was asked for.
local hovered



--- Colors on screen, and the ones they are fading from and to.
local shown = { cor.hsv2rgb( hue, saturation, value ) }
local full  = { cor.hsv2rgb( hue, saturation, 1 ) }
local colorFrom, colorTo = shown, shown
local fullFrom, fullTo = full, full

--- Color of the selector. It is the applied one, except while the wheel is
-- dragged, when it follows the cursor.
local selected = shown
local selectedFrom, selectedTo = shown, shown

--- Brightness of the wheel image, faded together with the colors.
local light = value
local lightFrom, lightTo = value, value



--- Border of a circle of this color: the same color, darker or lighter.
--
-- @param (number) r - Red, 0 to 255.
-- @param (number) g - Green.
-- @param (number) b - Blue.
-- @return (string) Rainmeter color.
local function edge( r, g, b )
	return cor.rgb2str( cor.outline( r, g, b ))
end



local function paintSelector()
	rain:var( 'SELECTOR',      cor.rgb2str( unpack( selected )))
	rain:var( 'SELECTOR_EDGE', edge( unpack( selected )))
end



--- Write the colors on screen to the skin variables and update the meters.
local function paint()
	local r, g, b = unpack( shown )
	local opacity = math.floor( alpha * 255 + 0.5 )

	rain:var( 'COLOR', cor.rgb2str( r, g, b, opacity < 255 and opacity or nil ))
	rain:var( 'RGB',   cor.rgb2str( r, g, b ))
	rain:var( 'ALPHA', opacity )

	paintSelector()
	rain:var( 'KNOB_EDGE',  edge( r, g, b ))
	-- what the opacity knob shows is the color over white
	rain:var( 'ALPHA_EDGE', edge( unpack( cor.mix({ 255, 255, 255 }, shown, alpha ))))

	rain:var( 'UI',    cor.rgb2str( unpack( cor.readable( shown, BACKGROUND, CONTRAST ))))
	rain:var( 'FULL',  cor.rgb2str( unpack( full )))
	rain:var( 'TINT',  math.floor( light * 255 + 0.5 ))

	for index, tone in ipairs( tones ) do
		rain:var( 'SWATCH'.. index,
			cor.rgb2str( cor.hsv2rgb( tone[1], tone[2], math.max( light, SWATCH_FLOOR ))))
	end

	rain:bang( '!UpdateMeterGroup theme' )
end



-- Objects animated without a meter of their own: `meter.animate` calls the
-- method with the name of the value, then `update`
local fader = {}

function fader:amount( text )
	local amount = tonumber( text )

	shown = cor.mix( colorFrom, colorTo, amount )
	full  = cor.mix( fullFrom, fullTo, amount )
	light = lightFrom + ( lightTo - lightFrom ) * amount
	selected = cor.mix( selectedFrom, selectedTo, amount )
end

function fader:update()
	paint()
end



-- the base meter, as `scale` of a Shape instance is the Scale modifier
local halo      = meter( 'halo' ).meter
local selector  = meter( 'selector' ).meter
local knob      = meter( 'knob' ).meter
local alphaKnob = meter( 'alphaKnob' ).meter

local lifter = {}

function lifter:lift( text )
	rain:var( 'LIFT', text )
end

function lifter:update()
	selector:update()
end



local startX, startY = cor.hs2wheel( hue, saturation, WHEEL_R )

local animations = {
	position = animate( selector, 220, 'outCubic' ):to({
		x = WHEEL_X + startX - SELECTOR_HALF,
		y = WHEEL_Y + startY - SELECTOR_HALF
	}),
	knob = animate( knob, 220, 'outCubic' ):to({ x = SLIDER_X + value * SLIDER_W - KNOB_HALF }),
	alpha = animate( alphaKnob, 220, 'outCubic' ):to({ x = SLIDER_X + alpha * SLIDER_W - KNOB_HALF }),
	halo = animate( halo, 180, 'outQuad' ):to({ scale = 1 }),
	lift = animate( lifter, 180, 'outQuad' ):to({ lift = 0 }),
	color = animate( fader, 250, 'outQuad' )
}



--- Move an animation from where it is to new values.
--
-- @param (table) animation - One of `animations`.
-- @param (table) values - Target values.
-- @param (boolean) [instant] - Go there at once.
local function glide( animation, values, instant )
	local same = true

	for key, target in pairs( values ) do
		same = same and animation.toValues[ key ] == target
	end

	if same then
		return
	end

	local from = {}

	for key, target in pairs( values ) do
		from[ key ] = instant and target or animation.current[ key ] or animation.toValues[ key ]
	end

	animation:from( from ):to( values ):restart()
end



local function glideSelector( h, s )
	local dx, dy = cor.hs2wheel( h, s, WHEEL_R )

	glide( animations.position, {
		x = WHEEL_X + dx - SELECTOR_HALF,
		y = WHEEL_Y + dy - SELECTOR_HALF
	})
end



--- Fade the theme to the selected color.
--
-- @param (boolean) [instant] - Change at once.
local function recolor( instant )
	local color = { cor.hsv2rgb( hue, saturation, value ) }
	local bright = { cor.hsv2rgb( hue, saturation, 1 ) }

	colorFrom, colorTo = instant and color or shown, color
	fullFrom, fullTo = instant and bright or full, bright
	lightFrom, lightTo = instant and value or light, value
	selectedFrom, selectedTo = instant and color or selected, color

	animations.color:from({ amount = 0 }):to({ amount = 1 }):restart()
end



--- Send the controls to the selected color.
--
-- @param (boolean) [instant] - Move the knob and the colors at once.
local function retarget( instant )
	glideSelector( hue, saturation )
	glide( animations.knob, { x = SLIDER_X + value * SLIDER_W - KNOB_HALF }, instant )
	glide( animations.alpha, { x = SLIDER_X + alpha * SLIDER_W - KNOB_HALF }, instant )
	recolor( instant )
end



local function newPalette()
	-- at full brightness, so a dark color does not lose its hue
	local r, g, b = cor.hsv2rgb( hue, saturation, 1 )

	tones = {}

	for index, color in ipairs( cor.harmonies( r, g, b, 5, 0.5 )) do
		tones[ index ] = { cor.rgb2hsv( unpack( color )) }
	end
end



local function whole( number )
	return math.floor( number + 0.5 )
end



--- Channels of a color as integers, as they may be in the middle of a fade.
local function bytes( color )
	return whole( color[1] ), whole( color[2] ), whole( color[3] )
end



--- Markdown of a dot painted with a color.
local function dot( r, g, b )
	return '[●]{' .. cor.rgb2str( r, g, b ) .. '}'
end



local function brightnessText()
	return ( 'Brightness %d%%' ):format( whole( value * 100 ))
end



local function opacityText()
	return ( 'Opacity %d%%' ):format( whole( alpha * 100 ))
end



--- Number with fixed decimals, without the sign of a negative zero.
local function fixed( number, places )
	local text = ( '%.' .. places .. 'f' ):format( number )

	return ( text:gsub( '^%-(0%.?0*)$', '%1' ))
end



--- `#RRGGBB` in capitals, with the alpha only when not opaque.
local function hexCode( r, g, b, opacity )
	local alphaPair = opacity == 255 and '' or ( '%02x' ):format( opacity )

	return ( cor.rgb2hex( r, g, b ) .. alphaPair ):upper()
end



--- Codes of a color in the formats of the card.
--
-- @param (number) r - Red, 0 to 255, integer.
-- @param (number) g - Green.
-- @param (number) b - Blue.
-- @param (number) opacity - 0 to 255. The codes carry it only below 255.
-- @return (table) List of `{ key, name, text }`.
local function codes( r, g, b, opacity )
	local solid = opacity == 255
	local a = solid and '' or 'a'
	local tail = solid and '' or ( ', %.2f' ):format( opacity / 255 )

	local hue, saturation, lightness = cor.rgb2hsl( r, g, b )
	local degrees, chroma, bright = cor.rgb2hsv( r, g, b )
	-- CIELAB of `cor` uses D65, not the D50 of CSS `lab()`, so it goes as numbers
	local labL, labA, labB = cor.rgb2lab( r, g, b )
	local okL, okA, okB = cor.rgb2oklab( r, g, b )

	return {
		{
			key = 'hex',
			name = 'HEX',
			text = hexCode( r, g, b, opacity )
		},
		{
			key = 'rgb',
			name = 'RGB',
			text = cor.rgb2str( r, g, b, not solid and opacity or nil )
		},
		{
			key = 'hsl',
			name = 'HSL',
			text = ( 'hsl%s(%d, %d%%, %d%%%s)' ):format( a,
				whole( hue * 360 ) % 360, whole( saturation * 100 ), whole( lightness * 100 ), tail )
		},
		{
			key = 'hsv',
			name = 'HSV',
			text = ( 'hsv%s(%d, %d%%, %d%%%s)' ):format( a,
				whole( degrees ) % 360, whole( chroma * 100 ), whole( bright * 100 ), tail )
		},
		{
			key = 'lab',
			name = 'LAB',
			text = fixed( labL, 1 ) .. ', ' .. fixed( labA, 1 ) .. ', ' .. fixed( labB, 1 ) .. tail
		},
		{
			key = 'oklab',
			name = 'OKLab',
			text = ( 'oklab(%s %s %s%s)' ):format( fixed( okL, 3 ), fixed( okA, 3 ), fixed( okB, 3 ),
				solid and '' or ' / ' .. fixed( opacity / 255, 2 ))
		},
		{
			key = 'int',
			name = 'INT',
			text = ( '0x%08X' ):format( cor.rgb2int( r, g, b, opacity ))
		}
	}
end



local function newTooltip( text, options )
	local merged = {}

	for _, source in ipairs({ TOOLTIP, options }) do
		for key, entry in pairs( source ) do
			merged[ key ] = entry
		end
	end

	return tooltip( text, merged )
end



--- Show the hint next to the cursor.
--
-- @param (string) text - Markdown.
-- @param (table) mode - `HOVER`, `LIVE` or `COPIED`.
local function showHint( text, mode )
	if hint then
		hint:update( text, mode )
	else
		hint = newTooltip( text, mode )
	end
end



local function hideTips()
	if hint then
		hint:hide()
	end

	if card then
		card:hide()
	end
end



--- A link of the card was clicked.
local function copy( key )
	local code = copies[ key ]

	if code then
		rain:bang( 'SetClip', code )
		showHint( 'Copied  `' .. code .. '`', COPIED )
	end
end



--- Show the codes of a color, with a link to copy each one.
--
-- @param (string) item - What the color is from.
-- @param (string) title - Name shown.
-- @param (table) color - `{ r, g, b }`. The codes carry the chosen opacity.
local function showCard( item, title, color )
	local r, g, b = bytes( color )
	local lines = { '|:--|:--|--:|' }

	for _, code in ipairs( codes( r, g, b, whole( alpha * 255 ))) do
		copies[ code.key ] = code.text
		lines[ #lines + 1 ] = ( '| %s | `%s` | [copy](%s) |' ):format( code.name, code.text, code.key )
	end

	local text = table.concat( lines, '\n' )
	local options = {
		title       = dot( r, g, b ) .. '  ' .. title,
		styles      = { link = cor.rgb2str( unpack( cor.readable({ r, g, b }, BACKGROUND, 4.5 ))) },
		interactive = true,
		delay       = 400,
		onlink      = copy
	}

	-- the card stays where it appeared, so the one of another item is made
	-- again, next to the cursor
	if card and cardItem ~= item then
		card:destroy()
		card = nil
	end

	cardItem = item

	if card then
		card:update( text, options )
	else
		card = newTooltip( text, options )
	end
end



--- Ask for a tooltip while the mouse is over a meter.
--
-- @param (string) name - Meter.
-- @param (function) show - Shows it.
local function bind( name, show )
	local target = meter( name ).meter

	target:event( 'over', function()
		if not drag then
			hovered = name
			show()
		end
	end )

	-- the next meter may be entered before this one is left
	target:event( 'leave', function()
		if not drag and hovered == name then
			hovered = nil
			hideTips()
		end
	end )
end



--- Skin coordinates of a point of the screen.
--
-- @param (number) x - Screen X.
-- @param (number) y - Screen Y.
-- @return (number, number) X and Y, or `nil` when the window cannot be read.
local function toSkin( x, y )
	local rect = rain:getRect()

	if not rect then
		return nil
	end

	-- the window is larger or smaller than the skin when Windows or Rainmeter scale it
	local scale = rect.w / WIDTH

	return ( x - rect.x ) / scale, ( y - rect.y ) / scale
end



--- Listen to the mouse until the button is released. The callback runs inside
-- the system hook, so it only takes note; the `dragging` timer does the work.
local function listen()
	mouse = {}

	listener = listener or assert( hotkey.mouse({
		button = 'left',
		on = { 'move', 'release' },
		focus = false,
		callback = function( event )
			if not mouse.released then
				mouse.x, mouse.y = event.x, event.y
				mouse.released = event.type == 'release'
			end
		end
	}))
end



--- Apply a position of the skin to the part being dragged.
--
-- @param (number) x - Skin X.
-- @param (number) y - Skin Y.
local function follow( x, y )
	if drag == 'wheel' then
		local h, s = cor.wheel2hs( x - WHEEL_X, y - WHEEL_Y, WHEEL_R )

		pending = { h, s }

		-- only the selector shows the color before the button is released; a fade
		-- still running must not take it back
		selected = { cor.hsv2rgb( h, s, value ) }
		selectedFrom, selectedTo = selected, selected
		paintSelector()
		glideSelector( h, s )

		local r, g, b = bytes( selected )
		showHint( dot( r, g, b ) .. '  `' .. hexCode( r, g, b, whole( alpha * 255 )) .. '`', LIVE )

	else
		local position = math.max( 0, math.min( 1, ( x - SLIDER_X ) / SLIDER_W ))

		-- the sliders answer at once, without easing
		if drag == 'alpha' then
			if position ~= alpha then
				alpha = position
				retarget( true )
			end

		elseif position ~= value then
			value = position
			retarget( true )
		end

		showHint( drag == 'alpha' and opacityText() or brightnessText(), LIVE )
	end
end



local function release()
	local part = drag
	drag = nil

	if part then
		hideTips()
	end

	if part == 'wheel' then
		glide( animations.halo, { scale = 1 })
		glide( animations.lift, { lift = 0 })

		if pending then
			hue, saturation = pending[1], pending[2]
			pending = nil
			newPalette()
			retarget()
		end
	end
end



--- Follows the mouse while the button is down. The animations draw.
local dragging = timer.every( 16, function()
	if mouse.x then
		local x, y = toSkin( mouse.x, mouse.y )
		mouse.x = nil

		if x then
			follow( x, y )
		end
	end

	if mouse.released then
		release()

		-- here, outside of the hotkey callback, removing is safe
		listener:remove()
		listener = nil
		return false
	end
end )



--- Functions called by the skin with `!CommandMeasure`.
picker = {}


--- Handle a mouse button press on a part that can be dragged.
--
-- @param (string) part - `'wheel'`, `'slider'` or `'alpha'`.
-- @param (string) name - Meter that was clicked.
-- @param (number) mouseX - `$MouseX$`, relative to that meter.
-- @param (number) mouseY - `$MouseY$`.
--
-- @usage LeftMouseDownAction=[!CommandMeasure lua "picker.press('wheel', 'wheel', $MouseX$, $MouseY$)"]
function picker.press( part, name, mouseX, mouseY )
	local x = tonumber( rain:var( '[' .. name .. ':X]' )) + mouseX
	local y = tonumber( rain:var( '[' .. name .. ':Y]' )) + mouseY

	-- the corners of the square image are outside the wheel
	if part == 'wheel' and math.sqrt(( x - WHEEL_X )^2 + ( y - WHEEL_Y )^2 ) > WHEEL_R + 12 then
		return
	end

	hideTips()
	drag = part

	if part == 'wheel' then
		glide( animations.halo, { scale = 0.9 })
		glide( animations.lift, { lift = 1 })
	end

	listen()
	follow( x, y )
	dragging:play()
end



--- Choose the color of a swatch.
--
-- @param (number) index - Position of the swatch, 1 to 5.
--
-- @usage LeftMouseDownAction=[!CommandMeasure lua "picker.swatch(1)"]
function picker.swatch( index )
	local tone = tones[ index ]

	hue, saturation, value = tone[1], tone[2], math.max( value, SWATCH_FLOOR )
	retarget()
end



--- End the drag. Backs up the listener when the button is released before it
-- exists.
--
-- @usage LeftMouseUpAction=[!CommandMeasure lua "picker.release()"]
function picker.release()
	mouse.released = true
end



--- Pick a color of the screen. The opacity is kept.
--
-- @usage LeftMouseUpAction=[!CommandMeasure lua "picker.eyedrop()"]
function picker.eyedrop()
	hideTips()

	eyedropper.pick( function( r, g, b )
		if r then
			hue, saturation, value = cor.rgb2hsv( r, g, b )
			newPalette()
			retarget()
		end
	end )
end



newPalette()


bind( 'eyedropper', function()
	showHint( 'Pick a color from the screen', HOVER )
end )

bind( 'selector', function()
	showCard( 'selector', 'Color', selected )
end )

for index = 1, #tones do
	bind( 'swatch' .. index, function()
		local tone = tones[ index ]
		local color = { cor.hsv2rgb( tone[1], tone[2], math.max( light, SWATCH_FLOOR )) }

		showCard( 'swatch' .. index, 'Swatch', color )
	end )
end

for _, name in ipairs({ 'slider', 'knob' }) do
	bind( name, function()
		showHint( brightnessText(), HOVER )
	end )
end

for _, name in ipairs({ 'alphaSlider', 'alphaKnob' }) do
	bind( name, function()
		showHint( opacityText(), HOVER )
	end )
end


function rain:init()
	paint()
	rain:bang( '!Redraw' )
end
