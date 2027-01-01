--- Calendar skin.
-- Month and week views with holidays (OpenWorkdays), principal moon phases
-- (calculated locally via Meeus algorithm) and custom events (`calendar.json`).
--
-- The calendar is rebuilt in place (no skin refresh) by `build`, which is
-- triggered by:
--
-- * `rain:init`: first load.
-- * `navigate` / `gotoday` / `toggleview`: buttons of the skin.
-- * `checkday`: called on each update; it only rebuilds when the day has changed.
--
-- Clicking a day selects it and opens the detail card.
--
-- Modules in `lua/`: `core` (state and settings), `grid` (days of a view),
-- `events` (content of the days), `render` (drawing), `details` (card of the
-- selected day) and `tips` (tooltips of the buttons).
-- @license GPL v2.0 License

local core    = require( 'core'    )
local grid    = require( 'grid'    )
local events  = require( 'events'  )
local render  = require( 'render'  )
local details = require( 'details' )
local tips    = require( 'tips'    )
local i18n    = require( 'i18n'    )
local DATE    = require( 'datetime.date' )



--- Draws the holidays that arrived after the build.
local function arrived()
	render.cells()

	local index = core.find( core.selected )

	if index then
		details.refresh( index )
	end
end



--- Rebuilds the calendar for the current view and anchor.
local function build()
	tips.hide()
	details.hide( true )

	core.grid     = core.mode == 'week' and grid.week( core.anchor ) or grid.month( core.anchor )
	core.builtday = DATE.today()

	local index = core.find( core.selected )

	if not index then
		core.selected = nil
	end

	events.load( arrived )
	render.all( index )

	if index then
		details.show( index )
	end
end



--- Selects a day, or clears the selection when it is clicked again.
local function choose( index )
	local day = core.grid[ index ]
	if not day then return end

	if core.selected == day.date then
		core.selected = nil
		render.select( nil )
		details.hide()

	else
		core.selected = day.date
		render.select( index )
		details.show( index )
	end
end



--- Moves the calendar by a number of months or weeks, as in the view.
-- @param (number) delta - Periods to move (negative goes back).
function navigate( delta )
	core.anchor   = grid.shift( core.anchor, core.mode, delta )
	core.selected = nil
	build()
end



--- Goes back to today.
function gotoday()
	core.anchor   = grid.today()
	core.selected = nil
	build()
end



--- Switches between the month and the week view, keeping the choice.
-- The week is the one of the selected day, else of today when it is on screen.
function toggleview()
	local selected = core.find( core.selected )
	local today    = core.find( DATE.today() )

	if selected then
		core.anchor = core.grid[ selected ].timestamp

	elseif today and core.grid[ today ].month == 'current' then
		core.anchor = grid.today()

	-- in the month view the anchor already is a day of the month
	elseif core.mode == 'week' then
		core.anchor = core.grid[ 4 ].timestamp
	end

	core.mode = core.mode == 'week' and 'month' or 'week'
	core.saveview()
	build()
end



--- Rebuilds the calendar only if the day has changed since the last build.
-- When the previous day was on screen, the view follows the new one.
function checkday()
	if DATE.today() == core.builtday then return end

	local previous = core.find( core.builtday )

	if previous and core.grid[ previous ].month == 'current' then
		core.anchor = grid.today()
	end

	build()
end



local function buttons()
	tips.bind( 'previous', function()
		return i18n( core.mode == 'week' and 'Previous week' or 'Previous month' )
	end, function( on ) render.hover( 'previous', on ) end )

	tips.bind( 'next', function()
		return i18n( core.mode == 'week' and 'Next week' or 'Next month' )
	end, function( on ) render.hover( 'next', on ) end )

	tips.bind( 'toggle', function()
		return i18n( core.mode == 'week' and 'Month view' or 'Week view' )
	end, function( on ) render.hover( 'toggle', on ) end )

	tips.bind( 'month', function()
		return i18n( 'Back to today' )
	end)

	for _, name in ipairs({ 'previous', 'next', 'toggle', 'month' }) do
		rain:bang( 'updateMeter', name )
	end
end



--- Called when the skin is initialized.
function rain:init()
	core.load()
	core.anchor = grid.today()

	render.setup( choose )
	buttons()
	build()
end



function rain:update()
	checkday()
end
