local fetch = require( 'fetch' )

local M = { name = 'openweathermap' }


-- Códigos OWM -> nomes descritivos (mesmo conjunto que o openmeteo)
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


local function query( cfg )
	if not cfg.apikey or cfg.apikey == '' then
		error( 'OpenWeatherMap: "apikey" não definida no depot.' )
	end

	return 'lat=' .. ( cfg.latitude  or -22.8039 ) ..
		'&lon='     .. ( cfg.longitude or -43.3722 ) ..
		'&units='   .. ( cfg.units     or 'metric' ) ..
		'&lang='    .. ( cfg.locale    or 'en'     ) ..
		'&appid='   .. cfg.apikey
end


function M.fetch( cfg )
	local q      = query( cfg )
	local result = {}

	-- Clima atual
	local curRes = fetch( 'https://api.openweathermap.org/data/2.5/weather?' .. q )
	if not curRes.ok then
		error( 'OpenWeatherMap: failed to fetch current weather.' )
	end
	local cur = curRes:json()

	table.insert( result, {
		feelsLike   = cur.main.feels_like,
		max         = cur.main.temp_max,
		min         = cur.main.temp_min,
		icon        = iconMap[ cur.weather[1].icon ] or 'unknown',
		timestamp   = cur.dt,
		weekDayName = 'Today',
		text        = cur.weather[1].main,
		phrase      = cur.weather[1].description:gsub( '^%l', string.upper )
	})

	-- Previsão 5d/3h
	local fcRes = fetch( 'https://api.openweathermap.org/data/2.5/forecast?' .. q )
	if not fcRes.ok then
		error( 'OpenWeatherMap: failed to fetch forecast.' )
	end
	local list = fcRes:json().list

	local today   = os.date( '%d' )
	local curDay  = nil
	local buckets = {}

	for _, item in ipairs( list ) do
		local day  = os.date( '%d', item.dt )
		local hour = tonumber( os.date( '%H', item.dt ))

		if day ~= today then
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

			-- Prefere ícone/texto do período diurno (até 15h)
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
			phrase      = b.phrase
		})
	end

	return result
end


return M
