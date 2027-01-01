--- Events of the days on screen: holidays of OpenWorkdays, `calendar.json` and
-- the principal phases of the moon.
--
-- The local events are ready when `load` returns and the holidays when their
-- request ends. Holidays are kept in memory until the skin is reloaded.
--
-- @module events
-- @license GPL v2.0 License

local fetch = require( 'fetch' )
local JSON  = require( 'json'  )
local DATE  = require( 'datetime.date' )
local core  = require( 'core' )

local M = {}


-- Values of `frequency` in `calendar.json`
local FREQUENCY = { yearly = true, monthly = true }

-- Values of `type` in `calendar.json`, in the order the events are listed
local RANK = { holiday = 1, birthday = 2, bill = 3, event = 4 }

local WEEKDAYS = {
	sunday    = 1,
	monday    = 2,
	tuesday   = 3,
	wednesday = 4,
	thursday  = 5,
	friday    = 6,
	saturday  = 7
}

local requests = {} -- in progress: requests[ req ] = true
local cache    = {} -- cache[ url ] = holidays by date



--- Days that show no event.
local function skipped( day )
	return core.SOCM and core.mode == 'month' and day.month ~= 'current'
end



--- Adds an event to a day, after the ones of the same type.
-- An unknown type is listed as `event`.
local function add( index, day, kind, title )
	if skipped( day ) then return end
	if type( title ) ~= 'string' or title == '' then return end

	kind = RANK[ kind ] and kind or 'event'

	local list     = core.events[ index ] or {}
	local position = #list + 1

	while position > 1 and RANK[ list[ position - 1 ].kind ] > RANK[ kind ] do
		position = position - 1
	end

	table.insert( list, position, { kind = kind, title = title })
	core.events[ index ] = list
end



--- Tells whether an event of `calendar.json` happens on a date.
-- A repeating event starts on the date it is written on. `yearly` keeps day and
-- month, `monthly` keeps the day; months without that day are skipped.
--
-- @param (table) event - `{ title, type, repeat, frequency, interval }`.
-- @param (string) first - Date the event is written on (`YYYY-MM-DD`).
-- @param (string) date - Date to check (`YYYY-MM-DD`).
-- @return (boolean)
local function occurs( event, first, date )
	if first == date then return true end
	if event[ 'repeat' ] ~= true or date < first then return false end

	local year1, month1, day1 = first:match( '(%d+)-(%d+)-(%d+)' )
	local year2, month2, day2 = date:match( '(%d+)-(%d+)-(%d+)' )

	if day1 ~= day2 then return false end

	local interval = math.max( 1, math.floor( tonumber( event.interval ) or 1 ))
	local years    = tonumber( year2 ) - tonumber( year1 )

	if event.frequency == 'yearly' then
		return month1 == month2 and years % interval == 0
	end

	if event.frequency == 'monthly' then
		return ( years * 12 + tonumber( month2 ) - tonumber( month1 )) % interval == 0
	end

	return false
end



--- Adds the events of `calendar.json`.
-- A missing or invalid file only leaves the calendar without them.
local function custom()
	local path = rain:absPath( 'calendar.json' )
	-- `json.load` logs its own failures
	local json = path and JSON.load( path )

	if type( json ) ~= 'table' then return end


	-- Recurring events by weekday pattern, e.g. "Monday:2" = 2nd Monday of the month.
	-- The year is ignored; matching is month + weekday + occurrence index.
	for _, pattern in ipairs( type( json.event ) == 'table' and json.event or {} ) do
		local name, nth = tostring( pattern.day ):match( '^(%a+):(%d+)$' )
		local weekday   = name and WEEKDAYS[ name:lower() ]
		local month     = tonumber( pattern.month )

		if weekday and month and nth then
			for index, day in ipairs( core.grid ) do
				if tonumber( day.date:sub( 6, 7 )) == month
				and day.weekday == weekday
				and math.floor(( day.day - 1 ) / 7 ) + 1 == tonumber( nth ) then
					add( index, day, pattern.type, pattern.title )
				end
			end
		end
	end


	-- Events by date, sorted so the list keeps the same order between builds
	local dates = {}

	for key, entry in pairs( json ) do
		if type( key ) == 'string' and key:match( '^%d%d%d%d%-%d%d%-%d%d$' ) and type( entry ) == 'table' then
			dates[ #dates + 1 ] = key
		end
	end

	table.sort( dates )


	for _, first in ipairs( dates ) do
		local entry = json[ first ]
		local list  = ( #entry > 0 ) and entry or { entry }

		for _, event in ipairs( list ) do
			if type( event ) == 'table' then
				if event[ 'repeat' ] == true and not FREQUENCY[ event.frequency ] then
					print.warn( 'Calendar: unknown frequency "'.. tostring( event.frequency ) ..'" on '.. first )
				end

				for index, day in ipairs( core.grid ) do
					if occurs( event, first, day.date ) then
						add( index, day, event.type, event.title )
					end
				end
			end
		end
	end
end



--- Sets the principal phases of the moon, calculated locally.
local function moons()
	for index, day in ipairs( core.grid ) do
		if not skipped( day ) then
			local _, _, name = DATE.moonphase( day.timestamp, 4 )
			core.moons[ index ] = name
		end
	end
end



--- Adds the holidays of a year to the days on screen.
local function apply( dict )
	for index, day in ipairs( core.grid ) do
		for _, name in ipairs( dict[ day.date ] or {} ) do
			add( index, day, 'holiday', name )
		end
	end
end



--- Requests the holidays of a year and keeps them in the cache.
-- On failure the error is logged and nothing changes.
local function request( url, changed )
	local req = fetch.async( url )
	requests[ req ] = true

	req:send(function( _, response )
		requests[ req ] = nil

		local data, reason

		if response.ok then
			data, reason = response:json()
		else
			reason = tostring( response.status ) ..'. '.. tostring( response.error )
		end

		local list = type( data ) == 'table' and data.holidays

		if type( list ) ~= 'table' then
			print.warn( 'Calendar: OpenWorkdays API: '.. tostring( reason or 'unexpected answer' ))
			return
		end


		local dict = {}

		for _, entry in pairs( list ) do
			if type( entry ) == 'table' and type( entry.date ) == 'string' then
				dict[ entry.date ] = dict[ entry.date ] or {}
				table.insert( dict[ entry.date ], entry.name )
			end
		end

		cache[ url ] = dict
		apply( dict )
		changed()
	end)
end



--- Collects the events of the days on screen.
-- Requests of the previous call still in progress are cancelled.
--
-- @param (function) changed - Called when holidays arrive later.
function M.load( changed )
	for req in pairs( requests ) do
		req:cancel()
		requests[ req ] = nil
	end

	core.events, core.moons = {}, {}

	custom()
	moons()


	local years = {}

	for _, day in ipairs( core.grid ) do
		if not skipped( day ) then
			years[ day.date:sub( 1, 4 ) ] = true
		end
	end

	for year in pairs( years ) do
		local url = 'https://openworkdays.com/api/v1/'.. core.code ..'/'.. year ..'.json'

		if cache[ url ] then
			apply( cache[ url ] )
		else
			request( url, changed )
		end
	end
end



return M
