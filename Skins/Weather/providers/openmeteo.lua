--- Open-Meteo weather provider.
-- Data source: Open-Meteo.com, licensed under CC BY 4.0.
-- The free API is restricted to non-commercial use and requires visible
-- attribution wherever the data is displayed (see `M.attribution`).
-- See NOTICE.md for details.
-- @module providers.openmeteo
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License
-- @see https://open-meteo.com/en/licence
-- @see https://open-meteo.com/en/terms

local fetch = require( 'fetch' )
local time  = require( 'datetime.date' )

local M = { name = 'openmeteo', title = 'Open-Meteo' }

--- Number of entries in the table of the next hours.
local HOURS = 5


--- Attribution required by the CC BY 4.0 data license.
-- @table attribution
-- @field text Credit shown next to the data.
-- @field url  Link to the data source.
-- @field note License and modification notice (tooltip).
M.attribution = {
	text = 'Weather data by Open-Meteo.com',
	url  = 'https://open-meteo.com/',
	note = 'Licensed under CC BY 4.0 (creativecommons.org/licenses/by/4.0). Modified: values rounded, conditions mapped and translated.',
}


--- Builds the request URL.
-- @param table cfg Provider configuration.
-- @return string Request URL.
-- @local
local function url( cfg )
	return 'https://api.open-meteo.com/v1/forecast?' ..
		'latitude='   .. ( cfg.latitude  or -22.8039 ) ..
		'&longitude=' .. ( cfg.longitude or -43.3722 ) ..
		'&current=apparent_temperature,is_day,weather_code,temperature_2m,relative_humidity_2m,' ..
			'wind_speed_10m,wind_direction_10m,wind_gusts_10m,pressure_msl,cloud_cover,visibility,uv_index' ..
		'&hourly=temperature_2m,weather_code,precipitation_probability' ..
		'&daily=temperature_2m_max,temperature_2m_min,weather_code,apparent_temperature_max,apparent_temperature_min,' ..
			'sunrise,sunset,precipitation_probability_max,precipitation_sum,wind_speed_10m_max,wind_gusts_10m_max,uv_index_max' ..
		'&forecast_days=4' ..
		'&timezone='  .. ( cfg.timezone  or 'auto' )
end


--- Maps a WMO weather code to text, phrase and icon name.
-- @param int     code  WMO weather code.
-- @param boolean isDay Whether it is daytime.
-- @param string  dt    Date string (YYYY-MM-DD).
-- @return table Fields: text, phrase, icon, date.
-- @local
local function mapWeather( code, isDay, dt )
	local dict = {
		[0]  = { text='Clear',              phrase='Clear sky',                    icon = isDay and 'clear-day'         or 'clear-night' },
		[1]  = { text='Mainly clear',       phrase='Mainly clear',                 icon = isDay and 'partly-cloudy-day' or 'partly-cloudy-night' },
		[2]  = { text='Partly cloudy',      phrase='Partly cloudy',                icon = isDay and 'partly-cloudy-day' or 'partly-cloudy-night' },
		[3]  = { text='Overcast',           phrase='Overcast',                     icon = 'cloudy' },
		[45] = { text='Fog',                phrase='Fog',                          icon = isDay and 'fog-day'           or 'fog-night' },
		[48] = { text='Rime fog',           phrase='Depositing rime fog',          icon = isDay and 'fog-day'           or 'fog-night' },
		[51] = { text='Drizzle',            phrase='Light drizzle',                icon = isDay and 'rain-day'          or 'rain-night' },
		[53] = { text='Drizzle',            phrase='Moderate drizzle',             icon = isDay and 'rain-day'          or 'rain-night' },
		[55] = { text='Drizzle',            phrase='Dense drizzle',                icon = isDay and 'rain-day'          or 'rain-night' },
		[56] = { text='Freezing drizzle',   phrase='Light freezing drizzle',       icon = isDay and 'sleet-day'         or 'sleet-night' },
		[57] = { text='Freezing drizzle',   phrase='Dense freezing drizzle',       icon = isDay and 'sleet-day'         or 'sleet-night' },
		[61] = { text='Rain',               phrase='Slight rain',                  icon = isDay and 'rain-day'          or 'rain-night' },
		[63] = { text='Rain',               phrase='Moderate rain',                icon = isDay and 'rain-day'          or 'rain-night' },
		[65] = { text='Heavy rain',         phrase='Heavy rain',                   icon = isDay and 'rain-day'          or 'rain-night' },
		[66] = { text='Freezing rain',      phrase='Light freezing rain',          icon = isDay and 'sleet-day'         or 'sleet-night' },
		[67] = { text='Freezing rain',      phrase='Heavy freezing rain',          icon = isDay and 'sleet-day'         or 'sleet-night' },
		[71] = { text='Snow',               phrase='Light snowfall',               icon = isDay and 'snow-day'          or 'snow-night' },
		[73] = { text='Snow',               phrase='Moderate snowfall',            icon = isDay and 'snow-day'          or 'snow-night' },
		[75] = { text='Heavy snow',         phrase='Heavy snowfall',               icon = isDay and 'snow-day'          or 'snow-night' },
		[77] = { text='Snow grains',        phrase='Snow grains',                  icon = isDay and 'snow-day'          or 'snow-night' },
		[80] = { text='Rain showers',       phrase='Slight rain showers',          icon = isDay and 'rain-day'          or 'rain-night' },
		[81] = { text='Rain showers',       phrase='Moderate rain showers',        icon = isDay and 'rain-day'          or 'rain-night' },
		[82] = { text='Heavy showers',      phrase='Violent rain showers',         icon = isDay and 'rain-day'          or 'rain-night' },
		[85] = { text='Snow showers',       phrase='Light snow showers',           icon = isDay and 'snow-day'          or 'snow-night' },
		[86] = { text='Snow showers',       phrase='Heavy snow showers',           icon = isDay and 'snow-day'          or 'snow-night' },
		[95] = { text='Thunderstorm',       phrase='Thunderstorm',                 icon = isDay and 'storm-day'         or 'storm-night' },
		[96] = { text='Thunderstorm',       phrase='Thunderstorm with hail',       icon = isDay and 'storm-day'         or 'storm-night' },
		[99] = { text='Severe thunderstorm',phrase='Thunderstorm with heavy hail', icon = isDay and 'storm-day'         or 'storm-night' },
	}

	if dict[ code ] then
		dict[ code ].date = time.todate( dt )
		return dict[ code ]
	end

	return {
		text   = 'Unknown',
		phrase = 'Unknown weather condition (code '.. tostring( code ) ..')',
		icon   = 'unknown',
		date   = time.todate( dt )
	}
end


--- Extracts `HH:MM` from a local ISO 8601 date and time.
-- @param string value Date and time, or a JSON `null`.
-- @return string Time, or nil.
-- @local
local function clock( value )
	if type( value ) == 'string' then
		return value:match( 'T(%d%d:%d%d)' )
	end
end


--- Adds to a day entry the details shown in its tooltip.
-- @param table entry Day entry.
-- @param table daily `daily` object of the response.
-- @param int   index Day, 1 is today.
-- @return table The same entry.
-- @local
local function details( entry, daily, index )
	entry.date       = time.todate( daily.time[ index ] )
	entry.feelsMax   = daily.apparent_temperature_max[ index ]
	entry.feelsMin   = daily.apparent_temperature_min[ index ]
	entry.sunrise    = clock( daily.sunrise[ index ] )
	entry.sunset     = clock( daily.sunset[ index ] )
	entry.rainChance = daily.precipitation_probability_max[ index ]
	entry.rain       = daily.precipitation_sum[ index ]
	entry.windMax    = daily.wind_speed_10m_max[ index ]
	entry.gustMax    = daily.wind_gusts_10m_max[ index ]
	entry.uvMax      = daily.uv_index_max[ index ]
	return entry
end


--- Lists the hours that follow the current one.
-- @param table data Decoded response.
-- @return table List of entries: time, temp, text, rainChance.
-- @local
local function nextHours( data )
	local hourly = data.hourly
	local hours  = {}

	for index, moment in ipairs( hourly.time ) do
		if #hours >= HOURS then break end

		if moment > data.current.time then
			table.insert( hours, {
				time       = moment:sub( 12, 13 ) .. 'h',
				temp       = hourly.temperature_2m[ index ],
				text       = mapWeather( hourly.weather_code[ index ], true, moment ).text,
				rainChance = hourly.precipitation_probability[ index ]
			})
		end
	end

	return hours
end


--- Fetches current weather and a 4-day forecast.
-- @param table cfg Provider configuration.
-- @return table List of day entries (index 1 = today), with the fields
-- `hours` (next hours) and `windUnit`.
-- @raise Error if the request or JSON parsing fails.
function M.fetch( cfg )
	local res = fetch( url( cfg ) )
	if not res.ok then
		error( 'Open-Meteo: failed to fetch data: '.. tostring( res.error ) )
	end

	local data = res:json()
	if not data then
		error( 'Open-Meteo: failed to parse JSON.' )
	end

	local result = {}

	local dict = mapWeather(
		data.current.weather_code,
		data.current.is_day == 1,
		data.daily.time[1]
	)

	table.insert( result, details({
		feelsLike     = data.current.apparent_temperature,
		temperature   = data.current.temperature_2m,
		humidity      = data.current.relative_humidity_2m,
		windSpeed     = data.current.wind_speed_10m,
		windDirection = data.current.wind_direction_10m,
		windGusts     = data.current.wind_gusts_10m,
		pressure      = data.current.pressure_msl,
		clouds        = data.current.cloud_cover,
		visibility    = data.current.visibility,
		uv            = data.current.uv_index,
		max           = data.daily.temperature_2m_max[1],
		min           = data.daily.temperature_2m_min[1],
		icon          = dict.icon,
		timestamp     = data.current.time,
		weekDayName   = 'Today',
		text          = dict.text,
		phrase        = dict.phrase:gsub( '^%l', string.upper )
	}, data.daily, 1 ))

	for index = 2, 4 do
		local d = mapWeather(
			data.daily.weather_code[ index ],
			true,
			data.daily.time[ index ]
		)

		local _, week = time.weekday( d.date )
		table.insert( result, details({
			max         = data.daily.temperature_2m_max[ index ],
			min         = data.daily.temperature_2m_min[ index ],
			icon        = d.icon,
			weekDayName = week,
			text        = d.text,
			phrase      = d.phrase:gsub( '^%l', string.upper )
		}, data.daily, index ))
	end

	result.hours    = nextHours( data )
	result.windUnit = 'km/h'

	return result
end


return M
