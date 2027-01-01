--- Weather, 7-day forecast, geocoding chain and daylight arc.
--
-- Copyright (C) 2026 F4Jonatas
--
-- This program is free software; you can redistribute it and/or modify
-- it under the terms of the GNU General Public License as published by
-- the Free Software Foundation; either version 2 of the License, or
-- (at your option) any later version. See the header of script.lua.
--
-- SPDX-License-Identifier: GPL-2.0-or-later
--
-- Derived in part from LuminaDesk 1.2.2 (LuminaHub.lua) by Antigravity, MIT
-- License. The original notice is kept in THIRD_PARTY_NOTICES.md.
--
-- @module weather

local meter = require( 'meter'     )
local fetch = require( 'fetch.url' )
local http  = require( 'http'      )
local ui    = require( 'ui'        )
local tips  = require( 'tips'      )
local Get, LogFetchError, Table, Text, UA_APP = http.Get, http.LogFetchError, http.Table, http.Text, http.UA_APP

local ICON_DIR = 'Icons\\' -- resolved by Rainmeter when the option is read

--- Open-Meteo answers with chunked encoding; HTTP/1.0 avoids the known issue.
local OPEN_METEO = { httpVersion = '1.0' }

-- glow of the weather card
local GLOW_NIGHT = '90,125,210'

-- fill of the columns of the forecast: today and the other days
local TODAY_REST, TODAY_HOVER = '255,255,255,18', '255,255,255,34'
local DAY_REST, DAY_HOVER     = '255,255,255,1' , '255,255,255,18'


local location = tostring( rain:var( 'Location' ) or 'Kuala Lumpur' )
local unit     = ( tostring( rain:var( 'TempUnit' )):upper() == 'F' ) and 'F' or 'C'

-- coordinates of the last geocoded location, so a refresh does not ask again
local place
-- what is on screen: nil until the first forecast of a location
local shown
-- invalidates late answers of an older weather chain
local token = 0

local view = {}



local function WeatherCodeInfo( code, isDay )
	code = tonumber( code )
	local day = ( isDay == nil ) or ( tonumber( isDay ) ~= 0 )

	if code == 0 then
		return day and 'clear_day' or 'clear_night', day and 'Clear Sky' or 'Clear Night'

	elseif code == 1 then
		return day and 'clear_day' or 'clear_night', 'Mainly Clear'

	elseif code == 2 then
		return day and 'partly_cloudy_day' or 'partly_cloudy_night', 'Partly Cloudy'

	elseif code == 3 then
		return 'cloudy', 'Overcast'

	elseif code == 45 or code == 48 then
		return 'fog', 'Foggy'

	elseif code and code >= 51 and code <= 57 then
		return 'drizzle', 'Light Drizzle'

	elseif code == 61 or code == 63 or code == 80 or code == 81 then
		return 'rain', 'Rain Showers'

	elseif code == 65 or code == 66 or code == 67 or code == 82 then
		return 'heavy_rain', 'Heavy Rain'

	elseif code and (( code >= 71 and code <= 77 ) or code == 85 or code == 86 ) then
		return 'snow', 'Snowfall'

	elseif code == 95 then
		return 'thunder', 'Thunderstorm'

	elseif code == 96 or code == 99 then
		return 'thunder_rain', 'Thunderstorm & Rain'

	end

	return day and 'partly_cloudy_day' or 'partly_cloudy_night', 'Unknown'
end


local MONTHS   = { 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec' }
local WEEKDAYS = { 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }


local function ParseISOTimeMinutes( isoStr )
	if type( isoStr ) ~= 'string' then
		return nil
	end

	local hh, mm = isoStr:match( 'T(%d%d):(%d%d)' )
	if not hh then
		return nil
	end

	return tonumber( hh ) * 60 + tonumber( mm )
end


-- `HH:MM` of an ISO time, or nil
local function Clock( isoStr )
	return type( isoStr ) == 'string' and isoStr:match( 'T(%d%d:%d%d)' ) or nil
end


local function FormatShortDayDate( isoDate, idx, isDay )
	local y, m, d
	if type( isoDate ) == 'string' then
		y, m, d = isoDate:match( '^(%d%d%d%d)%-(%d%d)%-(%d%d)' )
	end

	if not y then
		return '--', '--'
	end

	local dt = os.date( '*t', os.time({ year = tonumber( y ), month = tonumber( m ), day = tonumber( d ), hour = 12 }))
	local dayLabel

	if idx == 1 then
		dayLabel = ( isDay == 0 ) and 'Tonight' or 'Today'
	else
		dayLabel = WEEKDAYS[ dt.wday ] or '--'
	end

	return dayLabel, ( '%d %s' ):format( dt.day, MONTHS[ dt.month ] or '' )
end


--- Current wall-clock minutes of the forecast city.
--
-- Open-Meteo reports `utc_offset_seconds` for the city, so the arc follows the
-- city clock instead of the PC clock. Without the offset, the (older) ISO time
-- of the last forecast is used, then the PC clock as a last resort.
-- @return (number) Minutes since local midnight
local function GetCityMinutes()
	if shown and shown.offset then
		local t = os.date( '!*t', os.time() + shown.offset )
		return t.hour * 60 + t.min
	end

	local m = shown and ParseISOTimeMinutes( shown.time )
	if m then
		return m
	end

	local t = os.date( '*t' )
	return t.hour * 60 + t.min
end


--- Redraws the progress arc and the sun dot of [sunArc].
--
-- The geometry comes from the same variables used by the track in the `.ini`
-- (SunArcR, SunArcPad), so Shape (track), Shape2 (progress) and Shape3 (dot)
-- always lie on the same circle:
--   centre = ( R + Pad, R + Pad ), radius = R
local function UpdateSunArc()
	if not shown then
		return
	end

	local r      = tonumber( rain:var( 'SunArcR' )) or 58
	local pad    = tonumber( rain:var( 'SunArcPad' )) or 8
	local cx     = r + pad
	local cy     = r + pad

	local sr     = ParseISOTimeMinutes( shown.sunrise )
	local ss     = ParseISOTimeMinutes( shown.sunset )
	local nowMin = GetCityMinutes()

	if sr and ss and ss > sr and nowMin >= sr and nowMin <= ss then
		local p      = math.max( 0.03, math.min( 0.97, ( nowMin - sr ) / ( ss - sr )))
		local theta  = math.pi * ( 1.0 - p )
		local ex     = cx + r * math.cos( theta )
		local ey     = cy - r * math.sin( theta )

		view.arc:option( 'Shape2', string.format(
			'Arc %.2f,%.2f,%.2f,%.2f,%.2f,%.2f,0,0,0 | StrokeWidth 2.6 | Stroke Color %s,235 | StrokeStartCap Round | StrokeEndCap Round | Fill Color 0,0,0,0',
			cx - r, cy, ex, ey, r, r, ui.accent
		))

		view.arc:option( 'Shape3', string.format(
			'Ellipse %.2f,%.2f,3.8 | Fill Color 255,235,170,255 | StrokeWidth 1.5 | Stroke Color %s,255',
			ex, ey, ui.accent
		))

	else
		-- Night: soft luminous silver-white full arc
		view.arc:option( 'Shape2', string.format(
			'Arc %.2f,%.2f,%.2f,%.2f,%.2f,%.2f,0,0,0 | StrokeWidth 2.0 | Stroke Color 235,242,255,155 | StrokeStartCap Round | StrokeEndCap Round | Fill Color 0,0,0,0',
			cx - r, cy, cx + r, cy, r, r
		))

		view.arc:option( 'Shape3', 'Ellipse 0,0,0 | Fill Color 0,0,0,0 | StrokeWidth 0' )
	end

	ui.commit( 'weather' )
end


-- Placeholders of a location that has no forecast yet.
local function Clear( message )
	shown = nil

	view.location:text( location )
	view.icon:image( ICON_DIR .. 'partly_cloudy_day.png' )
	view.temp:text( '--°' )
	view.condition:text( message )
	view.details:text( '' )
	view.daylight:text( '' )
	view.sunrise:text( '' )
	view.sunset:text( '' )
	view.arc:option( 'Shape2', 'Ellipse 0,0,0 | Fill Color 0,0,0,0 | StrokeWidth 0' )
	view.arc:option( 'Shape3', 'Ellipse 0,0,0 | Fill Color 0,0,0,0 | StrokeWidth 0' )

	for i = 1, 7 do
		view.days[ i ].name:text( '--' )
		view.days[ i ].high:text( '--°' )
		view.days[ i ].low:text( '--°' )
	end

	ui.commit( 'weather' )
	ui.commit( 'forecast' )
end


--- A request failed. A forecast already on screen stays there.
local function OnError( message )
	if not shown then
		Clear( message )
		return
	end

	view.details:text( 'Offline, last update ' .. shown.at )
	ui.commit( 'weather' )
end


local function Degrees( value )
	value = tonumber( value )
	return value and string.format( '%d°', math.floor( value + 0.5 )) or nil
end


local function Percent( value )
	value = tonumber( value )
	return value and string.format( '%d%%', math.floor( value + 0.5 )) or nil
end


--- Renders an Open-Meteo forecast document.
-- @param (table) data - Decoded forecast JSON
local function OnForecastLoaded( data )
	if type( data.current ) ~= 'table' or type( data.daily ) ~= 'table' then
		OnError( 'Weather unavailable' )
		return
	end

	local cur   = data.current
	local daily = data.daily
	local isDay = tonumber( cur.is_day ) or 1
	local icon, description = WeatherCodeInfo( cur.weather_code, isDay )

	-- Match current hour in hourly.precipitation_probability
	local rain_chance
	local hourly  = Table( data.hourly )
	local hours   = Table( hourly.time )
	local chances = Table( hourly.precipitation_probability )

	if Text( cur.time ) then
		local prefix = cur.time:sub( 1, 13 ) -- "YYYY-MM-DDTHH"
		for i = 1, #hours do
			if Text( hours[ i ]) and hours[ i ]:sub( 1, 13 ) == prefix then
				rain_chance = tonumber( chances[ i ])
				break
			end
		end
	end

	rain_chance = rain_chance or tonumber( Table( daily.precipitation_probability_max )[ 1 ])

	shown = {
		at        = os.date( '%H:%M' ),
		time      = Text( cur.time ),
		offset    = tonumber( data.utc_offset_seconds ),
		sunrise   = Text( Table( daily.sunrise )[ 1 ]),
		sunset    = Text( Table( daily.sunset )[ 1 ]),
		icon      = icon,
		condition = description,
		humidity  = Percent( cur.relative_humidity_2m ),
		rain      = Percent( rain_chance ),
		feels     = Degrees( cur.apparent_temperature ),
		wind      = tonumber( cur.wind_speed_10m ),
		days      = {}
	}

	view.location:text( place.name )
	view.icon:image( ICON_DIR .. icon .. '.png' )
	view.temp:text( Degrees( cur.temperature_2m ) or '--°' )
	view.condition:text( description )

	local details = {}
	if shown.rain     then details[ #details + 1 ] = 'Rain ' .. shown.rain end
	if shown.humidity then details[ #details + 1 ] = 'Humidity ' .. shown.humidity end
	view.details:text( table.concat( details, '   ' ))

	view.sunrise:text( Clock( shown.sunrise ) or '' )
	view.sunset:text( Clock( shown.sunset ) or '' )

	local rise, set = ParseISOTimeMinutes( shown.sunrise ), ParseISOTimeMinutes( shown.sunset )
	if rise and set and set > rise then
		view.daylight:text( string.format( '%dh %02dm', math.floor(( set - rise ) / 60 ), ( set - rise ) % 60 ))
	else
		view.daylight:text( '' )
	end

	local glow = isDay ~= 0 and ui.accent or GLOW_NIGHT
	view.card:option( 'glow', ( view.glow:gsub( 'COLOR', glow )))

	local dates = Table( daily.time )
	local codes = Table( daily.weather_code )
	local highs = Table( daily.temperature_2m_max )
	local lows  = Table( daily.temperature_2m_min )
	local precs = Table( daily.precipitation_probability_max )
	local rises = Table( daily.sunrise )
	local sets  = Table( daily.sunset )

	for i = 1, 7 do
		local dayName, date = FormatShortDayDate( dates[ i ], i, i == 1 and isDay or 1 )
		local dayIcon, dayDescription = WeatherCodeInfo( codes[ i ], i == 1 and isDay or 1 )
		local column = view.days[ i ]

		column.name:text( dayName )
		column.icon:image( ICON_DIR .. dayIcon .. '.png' )
		column.high:text( Degrees( highs[ i ]) or '--' )
		column.low:text( Degrees( lows[ i ]) or '--' )

		shown.days[ i ] = {
			title       = dayName .. ', ' .. date,
			icon        = dayIcon,
			condition   = dayDescription,
			high        = Degrees( highs[ i ]),
			low         = Degrees( lows[ i ]),
			rain        = Percent( precs[ i ]),
			sunrise     = Clock( rises[ i ]),
			sunset      = Clock( sets[ i ])
		}
	end

	UpdateSunArc()
	ui.commit( 'forecast' )
end


--- Requests the 7-day forecast of the current place.
local function FetchForecast()
	local url = fetch.url( 'https://api.open-meteo.com/v1/forecast' )
	url.query.latitude      = place.lat
	url.query.longitude     = place.lon
	url.query.current       = 'temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,is_day'
	url.query.hourly        = 'precipitation_probability'
	url.query.daily         = 'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset'
	url.query.timezone      = 'auto'
	url.query.forecast_days = 7

	if unit == 'F' then
		url.query.temperature_unit = 'fahrenheit'
	end

	local current = token

	Get( url.href, UA_APP, function( response )
		if current ~= token then
			return
		end

		local data = response.ok and response:json()
		if type( data ) == 'table' then
			OnForecastLoaded( data )
			return
		end

		LogFetchError( 'forecast', response )
		OnError( 'Offline, click refresh' )
	end, OPEN_METEO )
end


-- Built-in fallback coordinates for major cities (if online geocoders ever time out)
local CITY_COORDS_FALLBACK = {
	['kuala lumpur'] = {   3.1390,  101.6869, 'Kuala Lumpur'    , 'MY' },
	['singapore'   ] = {   1.3521,  103.8198, 'Singapore'       , 'SG' },
	['penang'      ] = {   5.4141,  100.3288, 'Penang'          , 'MY' },
	['george town' ] = {   5.4141,  100.3288, 'George Town'     , 'MY' },
	['johor bahru' ] = {   1.4927,  103.7414, 'Johor Bahru'     , 'MY' },
	['hanoi'       ] = {  21.0285,  105.8542, 'Hanoi'           , 'VN' },
	['ho chi minh' ] = {  10.8231,  106.6297, 'Ho Chi Minh City', 'VN' },
	['bangkok'     ] = {  13.7563,  100.5018, 'Bangkok'         , 'TH' },
	['jakarta'     ] = {  -6.2088,  106.8456, 'Jakarta'         , 'ID' },
	['manila'      ] = {  14.5995,  120.9842, 'Manila'          , 'PH' },
	['taipei'      ] = {  25.0330,  121.5654, 'Taipei'          , 'TW' },
	['hong kong'   ] = {  22.3193,  114.1694, 'Hong Kong'       , 'HK' },
	['tokyo'       ] = {  35.6762,  139.6503, 'Tokyo'           , 'JP' },
	['osaka'       ] = {  34.6937,  135.5023, 'Osaka'           , 'JP' },
	['seoul'       ] = {  37.5665,  126.9780, 'Seoul'           , 'KR' },
	['beijing'     ] = {  39.9042,  116.4074, 'Beijing'         , 'CN' },
	['shanghai'    ] = {  31.2304,  121.4737, 'Shanghai'        , 'CN' },
	['shenzhen'    ] = {  22.5431,  114.0579, 'Shenzhen'        , 'CN' },
	['guangzhou'   ] = {  23.1291,  113.2644, 'Guangzhou'       , 'CN' },
	['sydney'      ] = { -33.8688,  151.2093, 'Sydney'          , 'AU' },
	['melbourne'   ] = { -37.8136,  144.9631, 'Melbourne'       , 'AU' },
	['london'      ] = {  51.5072,   -0.1276, 'London'          , 'GB' },
	['paris'       ] = {  48.8566,    2.3522, 'Paris'           , 'FR' },
	['new york'    ] = {  40.7128,  -74.0060, 'New York'        , 'US' },
	['los angeles' ] = {  34.0522, -118.2437, 'Los Angeles'     , 'US' },
	['san francisco'] = { 37.7749, -122.4194, 'San Francisco'   , 'US' },
	['dubai'       ] = {  25.2048,   55.2708, 'Dubai'           , 'AE' }
}


local function UsePlace( lat, lon, name, country )
	place = {
		query = location,
		lat   = lat,
		lon   = lon,
		name  = ( country and country ~= '' ) and ( name .. ', ' .. country ) or name
	}

	FetchForecast()
end


--- Sends the geocoding request of one step of the chain:
-- Open-Meteo, then Nominatim, then the built-in table.
-- @param (boolean) fallback - True for the Nominatim step
local function RequestGeo( fallback )
	local url, extra

	if not fallback then
		url = fetch.url( 'https://geocoding-api.open-meteo.com/v1/search' )
		url.query.name     = location
		url.query.count    = 1
		url.query.language = 'en'
		url.query.format   = 'json'
		extra = OPEN_METEO

	else
		url = fetch.url( 'https://nominatim.openstreetmap.org/search' )
		url.query.q      = location
		url.query.format = 'json'
		url.query.limit  = 1
	end

	local current = token

	Get( url.href, UA_APP, function( response )
		if current ~= token then
			return
		end

		local data = response.ok and response:json()
		local failed = type( data ) ~= 'table'

		if failed then
			LogFetchError( fallback and 'geo-nominatim' or 'geo', response )

		else
			-- Open-Meteo: { results = [ {...} ] }, Nominatim: [ {...} ]
			local r = Table( Table( fallback and data or data.results )[ 1 ])
			local lat = tonumber( fallback and r.lat or r.latitude )
			local lon = tonumber( fallback and r.lon or r.longitude )

			if lat and lon then
				local name = Text( r.name ) or ( Text( r.display_name ) and r.display_name:match( '^([^,]+)' )) or location
				UsePlace( lat, lon, name, Text( r.country_code ))
				return
			end
		end

		if not fallback then
			RequestGeo( true )
			return
		end

		local city = CITY_COORDS_FALLBACK[ location:lower() ]
		if city then
			UsePlace( city[1], city[2], city[3], city[4] )
			return
		end

		OnError( failed and 'Offline, click refresh' or 'City not found' )
	end, extra )
end


--- Reloads the weather. The screen only changes when the answer arrives.
local function Fetch()
	token = token + 1

	if place and place.query == location then
		FetchForecast()
	else
		RequestGeo( false )
	end
end


--- InputText handler: new weather location.
local function OnLocationInput()
	-- tostring: a zip code comes back from rain:var as a number
	local clean = string.trim( tostring( rain:var( 'InputBuffer' ) or '' ))
	if clean == '' then
		return
	end

	location = clean
	ui.save( 'Location', clean )
	Clear( 'Loading weather...' )
	Fetch()
end


--- Toggles Celsius / Fahrenheit and reloads the weather.
local function ToggleTempUnit()
	unit = ( unit == 'C' ) and 'F' or 'C'
	ui.save( 'TempUnit', unit )
	view.unit:text( '°' .. unit )
	ui.commit( 'header' )
	Clear( 'Loading weather...' )
	Fetch()
end


local function AskLocation()
	ui.ask( 'measureInputLocation' )
end


local function DayTip( index )
	local day = shown and shown.days[ index ]
	if not day then
		return
	end

	local text = tips.table({
		{ 'Condition'  , day.condition },
		{ 'High'       , day.high and day.high .. unit },
		{ 'Low'        , day.low and day.low .. unit },
		{ 'Rain chance', day.rain },
		{ 'Sunrise'    , day.sunrise },
		{ 'Sunset'     , day.sunset }
	})

	return text, { title = day.title, icon = rain:absPath( ICON_DIR .. day.icon .. '.png' ) }
end


local function CurrentTip()
	if not shown then
		return
	end

	local text = tips.table({
		{ 'Condition'  , shown.condition },
		{ 'Feels like' , shown.feels and shown.feels .. unit },
		{ 'Humidity'   , shown.humidity },
		{ 'Rain chance', shown.rain },
		{ 'Wind'       , shown.wind and string.format( '%.0f km/h', shown.wind ) },
		{ 'Sunrise'    , shown.sunrise and Clock( shown.sunrise ) },
		{ 'Sunset'     , shown.sunset and Clock( shown.sunset ) }
	})

	return text .. '\n\n[Updated ' .. shown.at .. ']{muted}', {
		title = tips.escape( place.name ),
		icon  = rain:absPath( ICON_DIR .. shown.icon .. '.png' )
	}
end


--- Get the meters and give them their mouse actions. Call it from `rain:init()`.
local function Init()
	view.location  = meter( 'location'  )
	view.unit      = meter( 'textUnit'  )
	view.card      = meter( 'weatherCard' )
	view.icon      = meter( 'currentIcon' )
	view.temp      = meter( 'currentTemp' )
	view.condition = meter( 'currentCondition' )
	view.details   = meter( 'currentDetails' )
	view.arc       = meter( 'sunArc'   )
	view.daylight  = meter( 'daylight' )
	view.sunrise   = meter( 'sunrise'  )
	view.sunset    = meter( 'sunset'   )
	-- gradient of the card, `COLOR` is replaced by the color of the moment
	view.glow      = tostring( view.card:option( 'glowBase' ))
	view.days      = {}

	view.unit:text( '°' .. unit )

	ui.button( 'btnUnit', ToggleTempUnit, function()
		return 'Switch to °' .. ( unit == 'C' and 'F' or 'C' )
	end )

	local function paintLocation( color )
		view.location:fontcolor( color )
		ui.touch( view.location )
	end

	local function locationTip()
		return 'Click to change the location'
	end

	for _, target in ipairs({ view.location, meter( 'pin' )}) do
		tips.bind( target, locationTip,
			function() paintLocation( ui.accent ) end,
			function() paintLocation( ui.text ) end
		)
		target:event( 'leftup', AskLocation )
		target:update()
	end

	tips.bind( view.card, CurrentTip )
	view.card:update()

	for i = 1, 7 do
		local column = meter( 'dayHit' .. i )
		local rest   = i == 1 and TODAY_REST or DAY_REST
		local hover  = i == 1 and TODAY_HOVER or DAY_HOVER

		local function paint( color )
			column:fill( color )
			ui.touch( column )
		end

		tips.bind( column,
			function() return DayTip( i ) end,
			function() paint( hover ) end,
			function() paint( rest ) end
		)
		column:update()

		view.days[ i ] = {
			name = meter( 'dayName' .. i ),
			icon = meter( 'dayIcon' .. i ),
			high = meter( 'dayHigh' .. i ),
			low  = meter( 'dayLow'  .. i )
		}
	end

	Clear( 'Loading weather...' )
end


return {
	init            = Init,
	fetch           = Fetch,
	updateSunArc    = UpdateSunArc,
	askLocation     = AskLocation,
	onLocationInput = OnLocationInput,
	toggleTempUnit  = ToggleTempUnit
}
