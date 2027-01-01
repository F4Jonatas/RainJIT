--- Visual layer of the calendar skin: window, cards, buttons and day cells.
--
-- A cell is a shape meter with its background, the fill of the selection, the
-- border and up to `MAX_DOTS` dots. Its number is a string meter above it.
-- The background of a day with a principal moon phase is a gradient with the
-- shape of the moon seen from the southern hemisphere.
--
-- @module render
-- @license GPL v2.0 License

local glass   = require( 'glass' )
local i18n    = require( 'i18n'  )
local meter   = require( 'meter' )
local animate = require( 'meter.animate' )
local core    = require( 'core'  )

local M = {}


local MAX_DOTS = 3
local EMPTY    = 'Rectangle 0,0,0,0 | StrokeWidth 0 | Fill Color 0,0,0,0'
local WEEKDAYS = { 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }

-- Icons of Segoe Fluent Icons in UTF-8
local ICON_TO_WEEK  = '\238\156\191' -- E73F, BackToWindow
local ICON_TO_MONTH = '\238\157\128' -- E740, FullScreen

local S = core.scale


local function number( name )
	return tonumber( rain:var( name )) or 0
end


-- Sizes of the skin variables, in pixels
local G = {
	pad    = number( 'PAD' ),
	cellw  = number( 'CELL_W' ),
	cellh  = number( 'CELL_H' ),
	stepx  = number( 'STEP_X' ),
	stepy  = number( 'STEP_Y' ),
	inset  = number( 'INSET' ),
	button = number( 'BUTTON' ),
	cardw  = number( 'CARD_W' ),
	cardy  = number( 'CARD_Y' ),
	width  = number( 'WIDTH' ),
	gridx  = number( 'GRID_X' ),
	gridy  = number( 'GRID_Y' ),
	radius = 14 * S, -- of the cards
	round  = 10 * S  -- of the cells
}

M.geometry = G


local COLOR = {}

for _, name in ipairs({
	'COLOR_WINDOW', 'COLOR_CARD', 'COLOR_DETAIL', 'COLOR_CARD_LINE', 'COLOR_CELL',
	'COLOR_CELL_LINE', 'COLOR_CELL_FADED', 'COLOR_LINE_FADED', 'COLOR_HOVER',
	'COLOR_TEXT', 'COLOR_MUTED', 'COLOR_FADED', 'COLOR_WEEKEND', 'ACCENT',
	'ON_ACCENT', 'DOT_HOLIDAY', 'DOT_BIRTHDAY', 'DOT_BILL', 'DOT_EVENT',
	'MOON_SKY', 'MOON_LIGHT'
}) do
	COLOR[ name ] = tostring( rain:var( name ))
end

M.color = COLOR


local state    = {} -- state[ index ] = { fill, lit, hover }
local fills    = {} -- animations of the selection, by cell
local hovered  = {} -- buttons under the mouse
local selected      -- index of the selected cell

local detail, dots = 0, {} -- height and dots of the detail card



local function set( name, option, value )
	rain:bang( 'setOption', name, option, value )
end



local function update( name )
	rain:bang( 'updateMeter', name )
end



local function redraw()
	rain:bang( 'redraw' )
end



local function rect( x, y, w, h, rx, ry )
	return ( 'Rectangle %.2f,%.2f,%.2f,%.2f,%.2f,%.2f' ):format( x, y, w, h, rx or 0, ry or rx or 0 )
end



local function solid( color )
	return ' | StrokeWidth 0 | Fill Color '.. color
end



local function outline( color, width )
	return ( ' | StrokeWidth %.2f | Stroke Color ' ):format( width or S ) .. color
end



--- Fill of a moon phase. Quarters need a gradient, written on the meter.
--
-- @param (string) name - Meter name.
-- @param (string) option - Name of the gradient.
-- @param (string) moon - Principal phase, in English.
-- @param (number) alpha - From 0 to 255.
-- @return (string) Fill modifier of the shape.
local function moonfill( name, option, moon, alpha )
	local sky   = COLOR.MOON_SKY ..','.. alpha
	local light = COLOR.MOON_LIGHT ..','.. alpha

	if moon == 'New Moon' then return 'Fill Color '.. sky end
	if moon == 'Full Moon' then return 'Fill Color '.. light end

	-- angle 180 starts at the left
	local left, right = light, sky

	if moon == 'Last Quarter' then
		left, right = sky, light
	end

	set( name, option, ( '180 | %s ; 0.0 | %s ; 0.5 | %s ; 0.5 | %s ; 1.0' ):format( left, left, right, right ))

	return 'Fill LinearGradient '.. option
end



--- Shape of the selection: it grows from the base of the cell, where it looks
-- like a lens while it is flat.
local function selection( index )
	local p = state[ index ].fill
	local h = G.cellh * p

	if h < 0.5 then return EMPTY end

	local rx = G.cellw / 2 + ( G.round - G.cellw / 2 ) * p

	return rect( 0, G.cellh - h, G.cellw, h, rx, G.round ) .. solid( COLOR.ACCENT )
end



local function background( index, day )
	local name  = 'cell'.. index
	local shape = rect( 0, 0, G.cellw, G.cellh, G.round )
	local moon  = core.moons[ index ]
	local faded = day.month ~= 'current'

	if moon then
		return shape ..' | StrokeWidth 0 | '.. moonfill( name, 'moon', moon, faded and 70 or 255 )
	end

	if state[ index ].hover then
		return shape .. solid( COLOR.COLOR_HOVER )
	end

	return shape .. solid( faded and COLOR.COLOR_CELL_FADED or COLOR.COLOR_CELL )
end



--- Border of the cell, dashed on today.
local function border( index, day )
	local width, color, dashes = S, COLOR.COLOR_CELL_LINE, ''

	if day.month ~= 'current' then
		color = COLOR.COLOR_LINE_FADED
	end

	if state[ index ].hover then
		width, color = 1.5 * S, COLOR.ACCENT
	end

	if day.istoday then
		width, dashes = 1.5 * S, ' | StrokeDashes 3,2'
		color = state[ index ].lit and COLOR.ON_ACCENT or COLOR.ACCENT
	end

	local half = width / 2

	return rect( half, half, G.cellw - width, G.cellh - width, G.round - half )
		..' | Fill Color 0,0,0,0'.. outline( color, width ) .. dashes
end



--- Color of the number, and whether it needs an outline: on the quarters it sits
-- between the dark and the lit halves.
local function number_color( index, day )
	local moon = core.moons[ index ]

	if state[ index ].lit then return COLOR.ON_ACCENT end

	if day.month ~= 'current' then return COLOR.COLOR_FADED end

	if moon == 'Full Moon' then return COLOR.MOON_SKY ..',255' end

	if moon then
		return '255,255,255,255', moon ~= 'New Moon'
	end

	if day.weekday == 1 or day.weekday == 7 then
		return COLOR.COLOR_WEEKEND
	end

	return COLOR.COLOR_TEXT
end



--- Writes a cell and its number. The caller redraws.
local function paint( index )
	local day = core.grid[ index ]
	if not day then return end

	local name = 'cell'.. index

	set( name, 'shape', background( index, day ))
	set( name, 'shape2', selection( index ))
	set( name, 'shape3', border( index, day ))


	local list  = core.events[ index ] or {}
	local total = math.min( #list, MAX_DOTS )

	for i = 1, MAX_DOTS do
		local event = i <= total and list[ i ]
		local shape = EMPTY

		if event then
			local x     = G.cellw / 2 + ( i - ( total + 1 ) / 2 ) * 7 * S
			local color = COLOR[ 'DOT_'.. event.kind:upper() ] ..','.. ( day.month == 'current' and 255 or 90 )

			if state[ index ].lit then
				color = COLOR.ON_ACCENT
			end

			shape = ( 'Ellipse %.2f,%.2f,%.2f' ):format( x, G.cellh - 6 * S, 2.3 * S ) .. solid( color )
		end

		set( name, 'shape'.. ( 3 + i ), shape )
	end


	local color, outlined = number_color( index, day )

	set( 'day'.. index, 'fontColor', color )
	set( 'day'.. index, 'stringEffect', outlined and 'Border' or 'None' )
	set( 'day'.. index, 'fontEffectColor', COLOR.MOON_SKY ..',255' )

	update( name )
	update( 'day'.. index )
end



local function setfill( index, value )
	local cell = state[ index ]
	cell.fill  = value

	-- number, border and dots change color once the fill is behind them
	local lit = value >= 0.4

	if lit ~= cell.lit then
		cell.lit = lit
		paint( index )

	else
		set( 'cell'.. index, 'shape2', selection( index ))
	end
end



local function fill( index, goal, ms, easing )
	if fills[ index ] then
		fills[ index ]:pause()
	end

	fills[ index ] = animate({
			fill   = function( _, value ) setfill( index, tonumber( value )) end,
			update = function() update( 'cell'.. index ) end
		}, ms, easing )
		:from({ fill = state[ index ].fill })
		:to({ fill = goal })
		:play()
end



--- Animates the selection to another cell.
--
-- @param (number) [index] - Cell to select, `nil` to clear the selection.
function M.select( index )
	if selected and selected ~= index then
		fill( selected, 0, 180, 'inCubic' )
	end

	selected = index

	if index then
		fill( index, 1, 240, 'outCubic' )
	end

	redraw()
end



--- Y of the bottom of the month card.
function M.bottom()
	local rows = math.ceil( #core.grid / 7 )

	return G.gridy + rows * G.stepy - ( G.stepy - G.cellh ) + G.inset
end



--- Draws the window, the cards, the buttons and the dots of the detail card.
--
-- @param (number) [height] - Visible height of the detail card. Omit to keep it.
-- @param (table) [marks] - `{{ x, y, kind|moon }, ... }`, with `height`.
function M.body( height, marks )
	if height then
		detail, dots = height, marks or {}
	end

	local bottom = M.bottom()
	local total  = bottom + detail + G.pad

	local function button( x, y, name )
		return rect( x, y, G.button, G.button, 8 * S )
			..' | Fill Color '.. ( hovered[ name ] and COLOR.COLOR_HOVER or COLOR.COLOR_CARD )
			.. outline( COLOR.COLOR_CELL_LINE )
	end

	set( 'body', 'shape', rect( 0, 0, G.width, total, 8 * S ) .. solid( COLOR.COLOR_WINDOW ))

	-- drawn before the month card, so it comes out from under it
	set( 'body', 'shape2', detail > 0.5
		and rect( G.pad, bottom - G.radius * 2, G.cardw, G.radius * 2 + detail, G.radius )
			..' | Fill Color '.. COLOR.COLOR_DETAIL .. outline( COLOR.COLOR_CARD_LINE )
		or EMPTY
	)

	set( 'body', 'shape3', rect( G.pad, G.cardy, G.cardw, bottom - G.cardy, G.radius )
		..' | Fill Color '.. COLOR.COLOR_CARD .. outline( COLOR.COLOR_CARD_LINE ))

	set( 'body', 'shape4', button( G.width - G.pad - G.button, 12 * S, 'toggle' ))
	set( 'body', 'shape5', button( G.pad + G.inset, G.cardy + 10 * S, 'previous' ))
	set( 'body', 'shape6', button( G.pad + G.cardw - G.inset - G.button, G.cardy + 10 * S, 'next' ))

	set( 'body', 'shape7', rect( G.gridx, G.cardy + 46 * S, G.cardw - G.inset * 2, 1 )
		.. solid( COLOR.COLOR_CARD_LINE ))


	for i = 1, 6 do
		local mark  = dots[ i ]
		local shape = EMPTY

		if mark and mark.moon then
			shape = ( 'Ellipse %.2f,%.2f,%.2f | ' ):format( mark.x, mark.y, 4.5 * S )
				.. moonfill( 'body', 'moonmark', mark.moon, 255 )
				.. outline( COLOR.MOON_LIGHT ..',255' )

		elseif mark then
			shape = ( 'Ellipse %.2f,%.2f,%.2f' ):format( mark.x, mark.y, 3.5 * S )
				.. solid( COLOR[ 'DOT_'.. mark.kind:upper() ] ..',255' )
		end

		set( 'body', 'shape'.. ( 7 + i ), shape )
	end

	update( 'body' )
end



--- Highlights a button under the mouse.
--
-- @param (string) name - `toggle`, `previous` or `next`.
-- @param (boolean) on
function M.hover( name, on )
	hovered[ name ] = on
	M.body()
	redraw()
end



--- Repaints the days, when events arrive.
function M.cells()
	for index = 1, #core.grid do
		paint( index )
	end

	redraw()
end



--- Places and draws everything for the days on screen.
--
-- @param (number) [index] - Selected cell, drawn without animation.
function M.all( index )
	selected = index


	local stamp = core.grid[ core.mode == 'week' and 4 or 15 ].timestamp

	set( 'month', 'text', i18n( os.date( '%B', stamp )) ..' '.. os.date( '%Y', stamp ))
	set( 'toggle', 'text', core.mode == 'week' and ICON_TO_MONTH or ICON_TO_WEEK )
	update( 'month' )
	update( 'toggle' )


	for i = 1, 42 do
		if fills[ i ] then
			fills[ i ]:pause()
			fills[ i ] = nil
		end

		state[ i ] = { fill = i == index and 1 or 0, lit = i == index, hover = false }

		local shown = core.grid[ i ] ~= nil
		local x     = G.gridx + (( i - 1 ) % 7 ) * G.stepx
		-- hidden cells stay on the first row, so they never stretch the window
		local y     = G.gridy + ( shown and math.floor(( i - 1 ) / 7 ) or 0 ) * G.stepy

		set( 'cell'.. i, 'x', x )
		set( 'cell'.. i, 'y', y )
		set( 'day'.. i, 'x', x + G.cellw / 2 )
		set( 'day'.. i, 'y', y + G.cellh / 2 - 2 * S )
		set( 'day'.. i, 'text', shown and core.grid[ i ].day or '' )

		-- the option, not `!HideMeter`, so an update never brings the meter back
		set( 'cell'.. i, 'hidden', shown and 0 or 1 )
		set( 'day'.. i, 'hidden', shown and 0 or 1 )

		if shown then
			paint( i )
		else
			update( 'cell'.. i )
			update( 'day'.. i )
		end
	end

	M.body()
	redraw()
end



--- Applies the glass effect, writes the fixed texts and binds the cells.
-- Call it from `rain:init()`.
--
-- @param (function) onclick - Receives the index of the clicked cell.
function M.setup( onclick )
	if core.glass then
		glass( rain.hwnd, {
			effect  = 'mica',
			dark    = core.dark or nil,
			corners = 'round'
		})
	end


	set( 'title', 'text', i18n( 'Calendar' ))
	update( 'title' )

	for i, key in ipairs( WEEKDAYS ) do
		set( 'weekday'.. i, 'text', i18n( key ))
		update( 'weekday'.. i )
	end


	for index = 1, 42 do
		local day = meter( 'day'.. index )

		day:event( 'over leave', function( _, event )
			if state[ index ] then
				state[ index ].hover = event.type == 'over'
				paint( index )
				redraw()
			end
		end)

		day:event( 'leftup', function()
			onclick( index )
		end)

		update( 'day'.. index )
	end
end



return M
