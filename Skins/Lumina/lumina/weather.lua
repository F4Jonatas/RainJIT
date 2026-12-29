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
-- @module lumina.weather

local meter = require( 'meter' )
local fetch = require( 'fetch.url' )
local S     = require( 'lumina.state' )
local http  = require( 'lumina.http' )
local Get, LogFetchError, Table, Text, UA_APP = http.Get, http.LogFetchError, http.Table, http.Text, http.UA_APP

local ICON_DIR = 'Icons\\' -- resolved by Rainmeter when the option is read

--- Open-Meteo answers with chunked encoding; HTTP/1.0 avoids the known issue.
local OPEN_METEO = { httpVersion = '1.0' }


local function WeatherCodeInfo( code, isDay )
	code = tonumber( code ) or 0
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

	elseif code >= 51 and code <= 57 then
		return 'drizzle', 'Light Drizzle'

	elseif code == 61 or code == 63 or code == 80 or code == 81 then
		return 'rain', 'Rain Showers'

	elseif code == 65 or code == 66 or code == 67 or code == 82 then
		return 'heavy_rain', 'Heavy Rain'

	elseif ( code >= 71 and code <= 77 ) or code == 85 or code == 86 then
		return 'snow', 'Snowfall'

	elseif code == 95 then
		return 'thunder', 'Thunderstorm'

	elseif code == 96 or code == 99 then
		return 'thunder_rain', 'Thunderstorm & Rain'

	end

	return day and 'partly_cloudy_day' or 'partly_cloudy_night', 'Partly Cloudy'
end


local MONTHS   = {'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec' }
local WEEKDAYS = { 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat' }

local function ParseISODateParts( dateStr )
	if type( dateStr ) ~= 'string' then
		return nil
	end

	local y, m, d = dateStr:match( '^(%d%d%d%d)%-(%d%d)%-(%d%d)' )
	if not y then
		return nil
	end

	return tonumber( y ), tonumber( m ), tonumber( d )
end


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


local function FormatShortDayDate( isoDate, idx, isDay )
	local y, m, d = ParseISODateParts( isoDate )
	if not y then return '--', '--' end

	local t = os.time({ year = y, month = m, day = d, hour = 12 })
	local dt = os.date( '*t', t)
	local dayLabel

	if idx == 1 then
		dayLabel = ( isDay == 0 ) and 'Tonight' or 'Today'
	else
		dayLabel = WEEKDAYS[ dt.wday ] or '--'
	end

	local dateLabel = ('%d %s'):format( dt.day, MONTHS[ dt.month ] or '' )
	return dayLabel, dateLabel
end


--- Current wall-clock minutes of the forecast city.
--
-- Open-Meteo reports `utc_offset_seconds` for the city, so the arc follows the
-- city clock instead of the PC clock. Without the offset, the (older) ISO time
-- of the last forecast is used, then the PC clock as a last resort.
-- @param (string|nil) currentIsoTime - `current.time` of the last forecast
-- @return (number) Minutes since local midnight
local function GetCityMinutes( currentIsoTime )
	if S.utcOffset then
		local t = os.date( '!*t', os.time() + S.utcOffset )
		return t.hour * 60 + t.min
	end

	local m = ParseISOTimeMinutes( currentIsoTime )
	if m then
		return m
	end

	local t = os.date( '*t' )
	return t.hour * 60 + t.min
end


--- Redraws the progress arc and the sun dot of [MeterSunArc].
--
-- The geometry comes from the same variables used by the track in skin.ini
-- (SunArcR, SunArcPad), so Shape (track), Shape2 (progress) and Shape3 (dot)
-- always lie on the same circle:
--   centre = ( R + Pad, R + Pad ) * scale, radius = R * scale
-- @param (string|nil) currentIsoTime - `current.time` of the last forecast
local function UpdateSunArc( currentIsoTime )
	local s      = S.scale or 1.0
	local radius = tonumber( rain:var( 'SunArcR' )) or 55
	local pad    = tonumber( rain:var( 'SunArcPad' )) or 8
	local cx     = ( radius + pad ) * s
	local cy     = ( radius + pad ) * s
	local r      = radius * s

	local sr     = ParseISOTimeMinutes( S.sunriseStr )
	local ss     = ParseISOTimeMinutes( S.sunsetStr )
	local nowMin = GetCityMinutes( currentIsoTime )

	local progress   = 0.0
	local isDaylight = false

	if sr and ss and ss > sr and nowMin >= sr and nowMin <= ss then
		progress   = ( nowMin - sr ) / ( ss - sr )
		isDaylight = true
	end

	if isDaylight then
		local p      = math.max( 0.03, math.min( 0.97, progress ))
		local theta  = math.pi * ( 1.0 - p )
		local ex     = cx + r * math.cos( theta )
		local ey     = cy - r * math.sin( theta )
		local accent = rain:var( 'AccentColor' ) or '235,168,68'

		rain:bang( 'setOption', 'MeterSunArc', 'Shape2', string.format(
			'arc %.2f,%.2f,%.2f,%.2f,%.2f,%.2f,0,0,0 | strokeWidth %.2f | stroke color %s,235 | strokeStartCap round | strokeEndCap round | fill color 0,0,0,0',
			cx - r, cy, ex, ey, r, r, 2.6 * s, accent
		))

		rain:bang( 'setOption', 'MeterSunArc', 'Shape3', string.format(
			'ellipse %.2f,%.2f,%.2f | fill color 255,235,170,255 | strokeWidth %.2f | stroke color %s,255',
			ex, ey, 3.8 * s, 1.5 * s, accent
		))

	else
		-- Night: soft luminous silver-white full arc
		rain:bang( 'setOption', 'MeterSunArc', 'Shape2', string.format(
			'arc %.2f,%.2f,%.2f,%.2f,%.2f,%.2f,0,0,0 | strokeWidth %.2f | stroke color 235,242,255,155 | strokeStartCap round | strokeEndCap round | fill color 0,0,0,0',
			cx - r, cy, cx + r, cy, r, r, 2.0 * s
		))

		rain:bang( 'setOption', 'MeterSunArc', 'Shape3', 'ellipse 0,0,0 | fill color 0,0,0,0 | strokeWidth 0' )
	end

	rain:bang( 'updateMeter', 'MeterSunArc' )
end


--- Shows the "weather unavailable" state.
local function OnGeoError()
	meter( 'MeterWeatherCond' ):text( 'Offline / Retry' ):update()
	rain:bang( 'redraw' )
end


--- Renders an Open-Meteo forecast document.
-- @param (table) data - Decoded forecast JSON
local function OnForecastLoaded( data )
	if not data or type( data.current ) ~= 'table' or type( data.daily ) ~= 'table' then
		OnGeoError()
		return
	end

	local cur   = data.current
	local daily = data.daily

	S.utcOffset = tonumber( data.utc_offset_seconds )

	local temp    = tonumber( cur.temperature_2m )
	local curTemp = temp and math.floor( temp + 0.5 ) or 0
	S.isDay = tonumber( cur.is_day ) or 1
	local curIcon, curDesc = WeatherCodeInfo( cur.weather_code, S.isDay )

	-- Match current hour in hourly.precipitation_probability
	local curPrecip = nil
	local hourly    = Table( data.hourly )
	local hours     = Table( hourly.time )
	local chances   = Table( hourly.precipitation_probability )

	if Text( cur.time ) then
		local curHourPrefix = cur.time:sub( 1, 13 ) -- "YYYY-MM-DDTHH"
		for i = 1, #hours do
			if Text( hours[ i ]) and hours[ i ]:sub( 1, 13 ) == curHourPrefix then
				curPrecip = tonumber( chances[ i ])
				break
			end
		end
	end

	if curPrecip == nil then
		curPrecip = tonumber( Table( daily.precipitation_probability_max )[ 1 ])
	end

	curPrecip = math.floor(( curPrecip or 0 ) + 0.5 )

	-- Update hero current weather
	rain:bang( 'setOption', 'MeterCurIcon', 'ImageName', ICON_DIR .. curIcon .. '.png' )
	rain:bang( 'setOption', 'MeterCurTemp', 'Text', string.format( '%d#SymDeg#', curTemp ))
	rain:bang( 'setOption', 'MeterCurPrecip', 'Text', string.format( '%d%%', curPrecip ))
	rain:bang( 'setOption', 'MeterWeatherCond', 'Text', curDesc )

	-- Sun arc
	S.sunriseStr = Text( Table( daily.sunrise )[ 1 ])
	S.sunsetStr  = Text( Table( daily.sunset )[ 1 ])
	UpdateSunArc( cur.time )

	-- Populate 7-day weekly forecast
	local dates = Table( daily.time )
	local codes = Table( daily.weather_code )
	local highs = Table( daily.temperature_2m_max )
	local lows  = Table( daily.temperature_2m_min )
	local precs = Table( daily.precipitation_probability_max )

	for i = 1, 7 do
		local dayLbl, dateLbl = FormatShortDayDate( dates[ i ], i, ( i == 1 ) and S.isDay or 1 )
		local dIcon, dDesc    = WeatherCodeInfo( codes[ i ], ( i == 1 ) and S.isDay or 1 )
		local high  = tonumber( highs[ i ])
		local low   = tonumber( lows[ i ])
		local hiStr = high and string.format( '%d#SymDeg#', math.floor( high + 0.5 )) or '--'
		local loStr = low  and string.format( '%d#SymDeg#', math.floor( low + 0.5 )) or '--'
		local pPct  = math.floor(( tonumber( precs[ i ]) or 0 ) + 0.5 )
		local tip   = string.format( '%s (%s): %s | Rain %d%%', dayLbl, dateLbl, dDesc, pPct )

		rain:bang( 'setOption', 'MeterDayName' .. i, 'Text', dayLbl )
		rain:bang( 'setOption', 'MeterDayDate' .. i, 'Text', dateLbl )
		rain:bang( 'setOption', 'MeterDayIcon' .. i, 'ImageName', ICON_DIR .. dIcon .. '.png' )
		rain:bang( 'setOption', 'MeterDayIcon' .. i, 'ToolTipText', tip )
		rain:bang( 'setOption', 'MeterDayHigh' .. i, 'Text', hiStr )
		rain:bang( 'setOption', 'MeterDayLow' .. i, 'Text', loStr )
	end

	rain:bang( 'updateMeterGroup', 'Weather' )
	rain:bang( 'redraw' )
end


--- Requests the 7-day forecast for a coordinate pair.
-- @param (number) lat
-- @param (number) lon
-- @param (string) displayName - Text shown in the location label
local function FetchForecastByCoords( lat, lon, displayName )
	S.locationDisplay = displayName
	meter( 'MeterLocation' ):text( S.locationDisplay ):update()
	rain:bang( 'redraw' )

	local url = fetch.url( 'https://api.open-meteo.com/v1/forecast' )
	url.query.latitude      = lat
	url.query.longitude     = lon
	url.query.current       = 'temperature_2m,relative_humidity_2m,weather_code,is_day'
	url.query.hourly        = 'precipitation_probability'
	url.query.daily         = 'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset'
	url.query.timezone      = 'auto'
	url.query.forecast_days = 7

	if S.tempUnit == 'F' then
		url.query.temperature_unit = 'fahrenheit'
	end

	local token = S.weatherToken

	Get( url.href, UA_APP, function( response )
		if token ~= S.weatherToken then
			return
		end

		local data = response.ok and response:json()
		if type( data ) == 'table' then
			OnForecastLoaded( data )
			return
		end

		LogFetchError( 'forecast', response )
		OnGeoError()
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


-- Forward declarations: geocoding is a three step chain
-- (Open-Meteo -> Nominatim -> built-in table) whose steps call each other.
local RequestGeo
local OnGeoConnectError


--- Handles a geocoder answer (Open-Meteo or Nominatim format).
-- @param (table) data - Decoded JSON
local function OnGeoLoaded( data )
	local lat, lon, name, cc

	if not S.geoFallbackUsed then
		-- Open-Meteo Geocoding format: { results = [ { latitude, longitude, name, country_code } ] }
		local r = Table( Table( data and data.results )[ 1 ])
		lat  = tonumber( r.latitude )
		lon  = tonumber( r.longitude )
		name = Text( r.name ) or S.location
		cc   = Text( r.country_code ) or ''

	else
		-- Nominatim OSM fallback format: [ { lat, lon, name, display_name } ]
		local r = Table( data and data[ 1 ])
		lat  = tonumber( r.lat )
		lon  = tonumber( r.lon )
		name = Text( r.name ) or ( Text( r.display_name ) and r.display_name:match( '^([^,]+)' )) or S.location
		cc   = ''
	end

	if not lat or not lon then
		if not S.geoFallbackUsed then
			OnGeoConnectError()
			return
		end

		meter( 'MeterWeatherCond' ):text( 'City not found' ):update()
		rain:bang( 'redraw' )
		return
	end

	local display = ( cc and cc ~= '' ) and ( name .. ', ' .. cc ) or name
	FetchForecastByCoords( lat, lon, display )
end


--- Sends the geocoding request of the current step of the chain.
-- @param (string) loc - Location text typed by the user
RequestGeo = function( loc )
	local url, extra

	if not S.geoFallbackUsed then
		url = fetch.url( 'https://geocoding-api.open-meteo.com/v1/search' )
		url.query.name     = loc
		url.query.count    = 1
		url.query.language = 'en'
		url.query.format   = 'json'
		extra = OPEN_METEO

	else
		url = fetch.url( 'https://nominatim.openstreetmap.org/search' )
		url.query.q      = loc
		url.query.format = 'json'
		url.query.limit  = 1
	end

	local token = S.weatherToken

	Get( url.href, UA_APP, function( response )
		if token ~= S.weatherToken then
			return
		end

		local data = response.ok and response:json()
		if type( data ) == 'table' then
			OnGeoLoaded( data )
			return
		end

		LogFetchError( S.geoFallbackUsed and 'geo-nominatim' or 'geo', response )
		OnGeoConnectError()
	end, extra )
end


--- Advances the geocoding chain after a failed or empty step.
OnGeoConnectError = function()
	if not S.geoFallbackUsed then
		S.geoFallbackUsed = true
		RequestGeo( S.location )
		return
	end

	-- Final fallback: built-in major cities coordinate table
	local fb = CITY_COORDS_FALLBACK[ S.location:lower() ]
	if fb then
		local display = ( fb[ 4 ] ~= '' ) and ( fb[ 3 ] .. ', ' .. fb[ 4 ]) or fb[ 3 ]
		FetchForecastByCoords( fb[ 1 ], fb[ 2 ], display )
		return
	end

	OnGeoError()
end


--- Reloads the weather for the current location and unit.
local function FetchWeather()
	if S.location == '' then
		S.location = 'Kuala Lumpur'
	end

	S.geoFallbackUsed = false
	S.weatherToken    = S.weatherToken + 1

	meter( 'MeterLocation' ):text( S.location ):update()
	meter( 'MeterUnitBtn' ):text( '#SymDeg#' .. S.tempUnit ):update()
	meter( 'MeterWeatherCond' ):text( 'Loading weather...' ):update()
	rain:bang( 'redraw' )

	RequestGeo( S.location )
end


--- Context menu / input handler: new weather location (InputText).
local function OnLocationInput()
	-- tostring: a zip code comes back from rain:var as a number
	local clean = string.trim( tostring( rain:var( 'InputBuffer' ) or '' ))
	if clean == '' then
		return
	end

	S.location = clean

	-- In memory (shown by the input box) and on disk
	rain:var( 'Location', clean )
	rain:var( 'Location', clean, S.settingsFile )
	FetchWeather()
end


--- Toggles Celsius / Fahrenheit and reloads the weather.
local function ToggleTempUnit()
	S.tempUnit = ( S.tempUnit == 'C' ) and 'F' or 'C'
	rain:var( 'TempUnit', S.tempUnit )
	rain:var( 'TempUnit', S.tempUnit, S.settingsFile )
	FetchWeather()
end

return {
	FetchWeather = FetchWeather,
	UpdateSunArc = UpdateSunArc,
	OnLocationInput = OnLocationInput,
	ToggleTempUnit = ToggleTempUnit
}
