--- Detail card of the selected day: date, distance from today, events and moon.
-- It comes out from under the month card and the window grows with it. A day
-- with nothing keeps it closed.
--
-- @module details
-- @license GPL v2.0 License

local animate = require( 'meter.animate' )
local i18n    = require( 'i18n' )
local core    = require( 'core' )
local render  = require( 'render' )

local M = {}


local MAX_LINES = 6
local TYPES     = { holiday = 'Holiday', birthday = 'Birthday', bill = 'Bill' }
local WEEKDAYS  = { 'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday' }

local S = core.scale
local G = render.geometry

local height    = 0  -- visible height of the card
local items     = {} -- meters of the open card: { name, y, bottom, mark, visible }
local animation
local shown          -- signature of the content on the card



local function set( name, option, value )
	rain:bang( 'setOption', name, option, value )
end



local function update( name )
	rain:bang( 'updateMeter', name )
end



--- How far a day is from today, such as `Tomorrow` or `in 12 days`.
--
-- @param (number) timestamp - Noon of the day.
-- @return (string)
local function distance( timestamp )
	local now   = os.date( '*t' )
	local today = os.time({ year = now.year, month = now.month, day = now.day, hour = 12 })
	local days  = math.floor(( timestamp - today ) / 86400 + 0.5 )

	if days == 0 then return i18n( 'Today' ) end
	if days == 1 then return i18n( 'Tomorrow' ) end
	if days == -1 then return i18n( 'Yesterday' ) end

	if days > 0 then
		return i18n({ one = 'in %{count} day', other = 'in %{count} days' }, { count = days })
	end

	return i18n({ one = '%{count} day ago', other = '%{count} days ago' }, { count = -days })
end



--- Lines of a day: its events and then the moon.
local function lines( index )
	local list = {}

	for _, event in ipairs( core.events[ index ] or {} ) do
		local label = TYPES[ event.kind ] and i18n( TYPES[ event.kind ] )
		local line  = { text = event.title, kind = event.kind }

		-- left out when the title already says it
		if label and not event.title:find( label, 1, true ) then
			line.text  = event.title ..'  · '.. label
			line.muted = true
		end

		list[ #list + 1 ] = line
	end

	if core.moons[ index ] then
		list[ #list + 1 ] = { text = i18n( core.moons[ index ] ), moon = core.moons[ index ] }
	end

	return list
end



local function signature( index, list )
	local parts = { core.grid[ index ].date }

	for _, line in ipairs( list ) do
		parts[ #parts + 1 ] = line.text
	end

	return table.concat( parts, '\n' )
end



--- Shows or hides a meter by its option, so an update keeps it that way.
local function visible( name, on )
	set( name, 'hidden', on and 0 or 1 )
	update( name )
end



--- Text height of a meter, which wraps with the width of the card.
local function measure( name, text )
	set( name, 'text', text )
	visible( name, true )

	local value = tonumber( rain:var( '[&'.. name ..':H]' ))

	visible( name, false )

	return ( value and value > 0 ) and value or 17 * S
end



--- Hides the texts. Their Y goes to the top, so they never stretch the window.
local function conceal()
	for _, item in ipairs( items ) do
		set( item.name, 'y', 0 )
		visible( item.name, false )
	end

	items = {}
end



--- Draws the card with a height, showing the texts it has already uncovered.
-- A text already on screen stays until the card is closed.
local function draw( value )
	height = value

	local edge  = render.bottom() + height + 2 * S
	local marks = {}

	for _, item in ipairs( items ) do
		if not item.visible and item.bottom <= edge then
			item.visible = true
			set( item.name, 'y', item.y )
			visible( item.name, true )
		end

		if item.visible and item.mark then
			marks[ #marks + 1 ] = item.mark
		end
	end

	render.body( height, marks )
end



local function stop()
	if animation then
		animation:pause()
		animation = nil
	end
end



local function move( goal, ms, easing, onfinish )
	animation = animate({ height = function( _, value ) draw( tonumber( value )) end }, ms, easing )
		:from({ height = height })
		:to({ height = goal })

	if onfinish then
		animation:onfinish( onfinish )
	end

	animation:play()
end



--- Writes the texts of a day and opens the card to their height.
local function open( index, list )
	local day = core.grid[ index ]
	local y   = render.bottom() + 10 * S

	local function place( name, text, gap, mark )
		local h = measure( name, text )

		if mark then
			mark.x, mark.y = G.gridx + 5 * S, y + 9 * S
		end

		items[ #items + 1 ] = { name = name, y = y, bottom = y + h, mark = mark }
		y = y + h + gap
	end


	place( 'dateline', i18n( '%{weekday}, %{month} %{day}', {
		weekday = i18n( WEEKDAYS[ day.weekday ] ),
		month   = i18n( os.date( '%B', day.timestamp )),
		day     = day.day
	}), 2 * S )

	place( 'distance', distance( day.timestamp ), 8 * S )


	local total = #list > MAX_LINES and MAX_LINES - 1 or #list

	for i = 1, total do
		local line = list[ i ]

		set( 'detail'.. i, 'inlinePattern', line.muted and '·.*$' or '(?!)' )
		place( 'detail'.. i, line.text, 4 * S, { kind = line.kind, moon = line.moon })
	end

	if total < #list then
		set( 'detail'.. MAX_LINES, 'inlinePattern', '(?!)' )
		place( 'detail'.. MAX_LINES, '+'.. ( #list - total ), 4 * S )
	end


	move( y - render.bottom() + 6 * S, 220, 'outCubic' )
end



--- Closes the card.
--
-- @param (boolean) [instant] - Without animation.
function M.hide( instant )
	stop()
	conceal()
	shown = nil

	if instant or height == 0 then
		height = 0
		render.body( 0 )

	else
		move( 0, 150, 'inCubic' )
	end

	rain:bang( 'redraw' )
end



--- Shows a day. An open card goes back under the month card first.
--
-- @param (number) index - Cell index.
function M.show( index )
	local list = lines( index )

	if #list == 0 then
		M.hide()
		return
	end

	stop()
	conceal()
	shown = signature( index, list )

	if height > 0 then
		move( 0, 140, 'inCubic', function() open( index, list ) end )

	else
		open( index, list )
	end

	rain:bang( 'redraw' )
end



--- Shows the selected day again when its content changed.
--
-- @param (number) index - Cell index.
function M.refresh( index )
	local list = lines( index )

	if #list > 0 and signature( index, list ) ~= shown then
		M.show( index )
	end
end



return M
