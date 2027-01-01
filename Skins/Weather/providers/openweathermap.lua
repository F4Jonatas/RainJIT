--- OpenWeatherMap weather provider.
-- Data source: OpenWeather, provided under CC BY-SA 4.0 / ODbL on the
-- Free, Startup and Developer subscriptions. Attribution to OpenWeather
-- is required wherever the data is displayed (see `M.attribution`).
-- See NOTICE.md for details.
-- @module providers.openweathermap
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License
-- @see https://openweathermap.org/guide

local fetch = require( 'fetch' )

local M = { name = 'openweathermap', title = 'OpenWeatherMap' }

--- Number of entries in the table of the next hours (3 hours apart).
local HOURS = 5


--- Attribution required by the CC BY-SA 4.0 / ODbL data license.
-- @table attribution
-- @field text Credit shown next to the data.
-- @field url  Link to the data source.
-- @field note License and modification notice (tooltip).
M.attribution = {
	text = 'Weather data by OpenWeather',
	url  = 'https://openweathermap.org/',
	note = 'Licensed under CC BY-SA 4.0 / ODbL. Modified: values rounded, aggregated per day, conditions mapped and translated.',
}


-- OWM icon codes -> descriptive names (same set used by openmeteo)
local iconMap = {
	['01d']='clear-day',         ['01n']='clear-night',
	['02d']='partly-cloudy-day', ['02n']='partly-cloudy-night',
	['03d']='cloudy',            ['03n']='cloudy',
	['04d']='cloudy',            ['04n']='cloudy',
	['09d']='rain-day',          ['09n']='rain-night',
	['10d']='rain-day',          ['10n']='rain-night',
	['11d']='storm-day',         ['11n']='storm-night',
	['13d']='snow-day',          ['13n']='snow-night',
	['50d']='fog-day',           ['50n']='fog-night',
}


--- Builds the request query string.
-- @param table cfg Provider configuration.
-- @return string Query string.
-- @raise Error if the API key is not set.
-- @local
local function query( cfg )
	if not cfg.apikey or cfg.apikey == '' then
		error( 'OpenWeatherMap: "apikey" is not set in the depot.' )
	end

	return 'lat=' .. ( cfg.latitude  or -22.8039 ) ..
		'&lon='     .. ( cfg.longitude or -43.3722 ) ..
		'&units='   .. ( cfg.units     or 'metric' ) ..
		'&lang='    .. ( cfg.locale    or 'en'     ) ..
		'&appid='   .. cfg.apikey
end


--- Keeps the largest, or the smallest, of two values that may be missing.
-- @local
local function pick( choose, current, value )
	if current and value then
		return choose( current, value )
	end
	return current or value
end


--- Adds one 3 hour slot to the rain and wind of a day entry.
-- @param table  entry Day entry.
-- @param table  item  Forecast slot.
-- @param number scale Factor from the API wind speed to the displayed one.
-- @local
local function accumulate( entry, item, scale )
	local amount = ( item.rain and item.rain['3h'] or 0 ) + ( item.snow and item.snow['3h'] or 0 )
	local wind   = item.wind or {}

	entry.rain       = ( entry.rain or 0 ) + amount
	entry.rainChance = pick( math.max, entry.rainChance, item.pop and item.pop * 100 )
	entry.windMax    = pick( math.max, entry.windMax, wind.speed and wind.speed * scale )
	entry.gustMax    = pick( math.max, entry.gustMax, wind.gust and wind.gust * scale )
end


--- Fetches current weather and a 4-day forecast.
-- @param table cfg Provider configuration.
-- @return table List of day entries (index 1 = today), with the fields
-- `hours` (next hours) and `windUnit`.
-- @raise Error if a request fails or the API key is missing.
function M.fetch( cfg )
	local q      = query( cfg )
	local result = {}

	-- Current weather
	local curRes = fetch( 'https://api.openweathermap.org/data/2.5/weather?' .. q )
	if not curRes.ok then
		error( 'OpenWeatherMap: failed to fetch current weather.' )
	end
	local cur = curRes:json()

	-- metric and standard units give m/s, imperial gives mph
	local imperial = cfg.units == 'imperial'
	local scale    = imperial and 1 or 3.6
	local wind     = cur.wind or {}
	local sys      = cur.sys  or {}

	table.insert( result, {
		feelsLike     = cur.main.feels_like,
		temperature   = cur.main.temp,
		humidity      = cur.main.humidity,
		windSpeed     = wind.speed and wind.speed * scale,
		windDirection = wind.deg,
		windGusts     = wind.gust and wind.gust * scale,
		pressure      = cur.main.pressure,
		clouds        = cur.clouds and cur.clouds.all,
		visibility    = cur.visibility,
		sunrise       = sys.sunrise and os.date( '%H:%M', sys.sunrise ),
		sunset        = sys.sunset  and os.date( '%H:%M', sys.sunset ),
		date          = cur.dt,
		max           = cur.main.temp_max,
		min           = cur.main.temp_min,
		icon          = iconMap[ cur.weather[1].icon ] or 'unknown',
		timestamp     = cur.dt,
		weekDayName   = 'Today',
		text          = cur.weather[1].main,
		phrase        = cur.weather[1].description:gsub( '^%l', string.upper )
	})

	-- 5 day / 3 hour forecast
	local fcRes = fetch( 'https://api.openweathermap.org/data/2.5/forecast?' .. q )
	if not fcRes.ok then
		error( 'OpenWeatherMap: failed to fetch forecast.' )
	end
	local list = fcRes:json().list

	local today   = os.date( '%d' )
	local curDay  = nil
	local buckets = {}
	local hours   = {}
	local now     = os.time()

	for _, item in ipairs( list ) do
		local day  = os.date( '%d', item.dt )
		local hour = tonumber( os.date( '%H', item.dt ))

		if #hours < HOURS and item.dt > now then
			table.insert( hours, {
				time       = os.date( '%H', item.dt ) .. 'h',
				temp       = item.main.temp,
				text       = item.weather[1].main,
				rainChance = item.pop and item.pop * 100
			})
		end

		if day == today then
			accumulate( result[1], item, scale )
		else
			if day ~= curDay then
				curDay = day
				buckets[ #buckets + 1 ] = {
					date   = item.dt,
					icon   = iconMap[ item.weather[1].icon ] or 'unknown',
					text   = item.weather[1].main,
					phrase = item.weather[1].description:gsub( '^%l', string.upper ),
					max    = item.main.temp_max,
					min    = item.main.temp_min,
				}
			else
				local b = buckets[ #buckets ]
				if item.main.temp_max > b.max then b.max = item.main.temp_max end
				if item.main.temp_min < b.min then b.min = item.main.temp_min end
			end

			local bucket = buckets[ #buckets ]
			accumulate( bucket, item, scale )
			bucket.feelsMax = pick( math.max, bucket.feelsMax, item.main.feels_like )
			bucket.feelsMin = pick( math.min, bucket.feelsMin, item.main.feels_like )

			-- Prefer the daytime icon/text (up to 15h)
			if hour <= 15 then
				local b = buckets[ #buckets ]
				b.icon   = iconMap[ item.weather[1].icon ] or 'unknown'
				b.text   = item.weather[1].main
				b.phrase = item.weather[1].description:gsub( '^%l', string.upper )
			end
		end
	end

	for _, b in ipairs( buckets ) do
		if #result >= 4 then break end
		table.insert( result, {
			max         = b.max,
			min         = b.min,
			icon        = b.icon,
			weekDayName = os.date( '%A', b.date ),
			text        = b.text,
			phrase      = b.phrase,
			date        = b.date,
			feelsMax    = b.feelsMax,
			feelsMin    = b.feelsMin,
			rain        = b.rain,
			rainChance  = b.rainChance,
			windMax     = b.windMax,
			gustMax     = b.gustMax
		})
	end

	result.hours    = hours
	result.windUnit = imperial and 'mph' or 'km/h'

	return result
end


return M
