--- Tinta color picker.
-- Handles the color wheel, the brightness and opacity sliders, the swatches and
-- the eyedropper of the skin. All color math lives in the `cor` module and the
-- animations are made by `meter.animate`.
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


local dp = depot()
local useGlass = dp:get( 'glass' )

if useGlass then
	glass( rain.hwnd, {
		effect  = 'mica',
		dark    = glass.isDark(),
		corners = 'round',
	})
end


local function winTheme()
	local wapi = import( 'winapi' )
	local reg = wapi.open_reg_key( [[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize]] )
	local value = reg:get_value( 'AppsUseLightTheme' )
	reg:close()

	return value
end



local WIDTH      = rain:var( 'WIDTH' )
local WHEEL_X    = rain:var( 'WHEEL_X' )
local WHEEL_Y    = rain:var( 'WHEEL_Y' )
local WHEEL_R    = rain:var( 'WHEEL_R' )
local SLIDER_X   = rain:var( 'SLIDER_X' )
local SLIDER_W   = rain:var( 'SLIDER_W' )
local SWATCH_X   = rain:var( 'SWATCH_X' )
local SWATCH_GAP = rain:var( 'SWATCH_GAP' )

--- Half of the size of the selector and of the slider knob meters.
local SELECTOR_HALF, KNOB_HALF = 16, 12

--- Lowest contrast of text and icons against the background, and the gray
-- close to what the glass shows with each app theme.
local CONTRAST = 3
local BACKGROUND = glass.isDark() and { 32, 32, 32 } or { 243, 243, 243 }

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
	end
end



local function release()
	local part = drag
	drag = nil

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


--- Handle a mouse button press on a part of the skin.
--
-- @param (string) part - `'wheel'`, `'slider'`, `'alpha'` or `'swatch'`.
-- @param (string) name - Meter that was clicked.
-- @param (number) mouseX - `$MouseX$`, relative to that meter.
-- @param (number) mouseY - `$MouseY$`.
--
-- @usage LeftMouseDownAction=[!CommandMeasure lua "picker.press('wheel', 'wheel', $MouseX$, $MouseY$)"]
function picker.press( part, name, mouseX, mouseY )
	local x = tonumber( rain:var( '[' .. name .. ':X]' )) + mouseX
	local y = tonumber( rain:var( '[' .. name .. ':Y]' )) + mouseY

	if part == 'swatch' then
		local tone = tones[ math.floor(( x - SWATCH_X ) / SWATCH_GAP + 0.5 ) + 1 ]

		if not tone then
			return
		end

		hue, saturation, value = tone[1], tone[2], math.max( value, SWATCH_FLOOR )
		retarget()

	else
		-- the corners of the square image are outside the wheel
		if part == 'wheel' and math.sqrt(( x - WHEEL_X )^2 + ( y - WHEEL_Y )^2 ) > WHEEL_R + 12 then
			return
		end

		drag = part

		if part == 'wheel' then
			glide( animations.halo, { scale = 0.9 })
			glide( animations.lift, { lift = 1 })
		end

		listen()
		follow( x, y )
		dragging:play()
	end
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
	eyedropper.pick( function( r, g, b )
		if r then
			hue, saturation, value = cor.rgb2hsv( r, g, b )
			newPalette()
			retarget()
		end
	end )
end



newPalette()


function rain:init()
	paint()
	rain:bang( '!Redraw' )
end
