--- Shared state, constants and settings of the calendar skin.
--
-- @module core
-- @license GPL v2.0 License

local depot = require( 'depot' )
local i18n  = require( 'i18n'  )

local core = {}


core.dp    = depot()
core.scale = tonumber( rain:var( 'SCALE' )) or 1
core.dark  = tostring( rain:var( 'GLOBALS_THEME' )):upper() ~= 'LIGHT'

-- Settings, read from the depot by `core.load`.
core.code  = 'br'
core.SOCM  = false -- Show events only for the current month (ignores prev/next month cells).
core.glass = true
core.mode  = 'month' -- `month` or `week`, changed by the button of the header


-- State
core.anchor   = nil -- Noon of a day of the displayed month or week.
core.selected = nil -- Date (`YYYY-MM-DD`) of the selected day.
core.builtday = nil -- Date (`YYYY-MM-DD`) of the last build.
core.grid     = {}  -- Days on screen, see `grid`.
core.events   = {}  -- events[ cellIndex ] = {{ kind, title }, ... }
core.moons    = {}  -- moons[ cellIndex ] = name of a principal phase, in English.


-- Get and set current system language
i18n.language()



--- Reads the settings saved in the depot. Call it from `rain:init()`: a depot
-- with a password only answers after it.
function core.load()
	core.code  = tostring( core.dp:get( 'country-code', 'BR' )):lower()
	core.SOCM  = tostring( core.dp:get( 'show-only-current-month', false )) == 'true'
	core.glass = tostring( core.dp:get( 'glass', true )) ~= 'false'
	core.mode  = tostring( core.dp:get( 'view', 'month' )) == 'week' and 'week' or 'month'
end



--- Saves the view chosen by the user.
function core.saveview()
	local ok, reason = core.dp:set( 'view', core.mode )

	if not ok then
		print.warn( 'Calendar: view not saved. '.. tostring( reason ))
	end
end



--- Index of a date in the days on screen.
--
-- @param (string) [date] - `YYYY-MM-DD`.
-- @return (number|nil)
function core.find( date )
	for index, day in ipairs( core.grid ) do
		if day.date == date then
			return index
		end
	end
end



return core
