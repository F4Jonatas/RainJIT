--- Tooltips of the skin, drawn by the `tooltip` module. There is one on screen
-- at a time, next to the mouse, shown a moment after it stops on an area.
-- Values the provider does not give are left out.
--
-- @module tips
-- @author F4Jonatas
-- @license GPL v2.0 License


require( 'math.utils' )

local tooltip = require( 'tooltip' )
local meter   = require( 'meter'   )
local i18n    = require( 'i18n'    )


local M = {}


local BASE = {
	font            = 'Segoe UI',
	fontSize        = 10,
	titleFontSize   = 11,
	backdrop        = 'acrylic',
	backdropCorner  = 'round',
	backgroundColor = 0x00000080,
	dark            = true,
	margin          = 12,
	maxWidth        = 360,
	fadeDuration    = 150,
	delay           = 400
}

local COMPASS = { 'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW' }


local popup, owner



--- Text of a number rounded and followed by its unit.
-- A missing value, or a JSON `null`, gives `nil`.
--
-- @param (number) value
-- @param (string) [unit]
-- @return (string|nil)
local function number( value, unit )
	if type( value ) == 'number' then
		return math.round( value ) .. ( unit or '' )
	end
end


--- Translation of a text that may come from the network, safe for Markdown.
local function safe( text )
	return tooltip.escape( i18n( tostring( text )))
end


--- Markdown table of two columns: names at the left, values at the right.
--
-- @param (table) rows - List of `{ name, value }`. A row without value is left out.
-- @return (string)
local function columns( rows )
	local lines = { '|:--|--:|' }

	for _, row in ipairs( rows ) do
		if row[2] then
			lines[ #lines + 1 ] = '| ' .. i18n( row[1] ) .. ' | ' .. row[2] .. ' |'
		end
	end

	return table.concat( lines, '\n' )
end


--- Name of the direction the wind comes from.
local function compass( degrees )
	if type( degrees ) == 'number' then
		return i18n( COMPASS[ math.floor( degrees / 45 + 0.5 ) % 8 + 1 ])
	end
end


local function wind( speed, gusts, unit, direction )
	local text = number( speed, ' ' .. unit )
	if not text then return end

	local from = compass( direction )
	if from then
		text = text .. ' ' .. from
	end

	local gust = number( gusts )
	if gust then
		text = text .. ', ' .. i18n( 'gusts of %{speed}', { speed = gust })
	end

	return text
end


local function sun( item )
	if item.sunrise and item.sunset then
		return item.sunrise .. ' – ' .. item.sunset
	end
end


local function rainfall( item )
	local text = number( item.rainChance, '%' )

	if type( item.rain ) == 'number' and item.rain > 0 then
		local amount = string.format( '%.1f mm', item.rain )
		text = text and text .. ', ' .. amount or amount
	end

	return text
end


local function pair( high, low )
	local first, second = number( high, '°' ), number( low, '°' )

	if first and second then
		return first .. ' / ' .. second
	end
end


--- Table of the next hours, or `nil` without them.
local function hourly( hours )
	if not hours or #hours == 0 then return end

	local lines = {
		'| ' .. i18n( 'Hour' ) .. ' | ' .. i18n( 'Temp' ) .. ' | ' .. i18n( 'Condition' ) .. ' | ' .. i18n( 'Rain' ) .. ' |',
		'|:--|--:|:--|--:|'
	}

	for _, hour in ipairs( hours ) do
		lines[ #lines + 1 ] = string.format( '| %s | %s | %s | %s |',
			hour.time,
			number( hour.temp, '°' ) or '',
			safe( hour.text ),
			number( hour.rainChance, '%' ) or '' )
	end

	return table.concat( lines, '\n' )
end



--- Content of the tooltip of the current weather.
--
-- @param (table) forecast - Results of the provider.
-- @return (string|nil) Title.
-- @return (string|nil) Markdown text.
function M.now( forecast )
	local item = forecast and forecast[1]
	if not item then return end

	local temperature = number( item.temperature, '°' )
	local feels       = number( item.feelsLike, '°' )

	if temperature and feels then
		temperature = temperature .. ' (' .. i18n( 'feels like %{value}', { value = feels }) .. ')'
	end

	local visibility
	if type( item.visibility ) == 'number' then
		visibility = number( item.visibility / 1000, ' km' )
	end

	local text = columns({
		{ 'Temperature', temperature },
		{ 'Humidity',    number( item.humidity, '%' ) },
		{ 'Wind',        wind( item.windSpeed, item.windGusts, forecast.windUnit, item.windDirection ) },
		{ 'Pressure',    number( item.pressure, ' hPa' ) },
		{ 'Cloud cover', number( item.clouds, '%' ) },
		{ 'Visibility',  visibility },
		{ 'UV index',    number( item.uv ) },
		{ 'Daylight',    sun( item ) }
	})

	local hours = hourly( forecast.hours )
	if hours then
		text = text .. '\n\n' .. hours
	end

	return safe( item.phrase ), text
end



--- Content of the tooltip of one day.
--
-- @param (table) forecast - Results of the provider.
-- @param (number) index - Day, 1 is today.
-- @return (string|nil) Title.
-- @return (string|nil) Markdown text.
function M.day( forecast, index )
	local item = forecast and forecast[ index ]
	if not item then return end

	local title = i18n( item.weekDayName )

	if item.date then
		title = title .. ', ' .. i18n( '%{month}/%{day}', {
			day   = os.date( '%d', item.date ),
			month = os.date( '%m', item.date )
		})
	end

	local text = safe( item.phrase ) .. '\n\n' .. columns({
		{ 'High / Low', pair( item.max, item.min ) },
		{ 'Feels like', pair( item.feelsMax, item.feelsMin ) },
		{ 'Rain',       rainfall( item ) },
		{ 'Wind',       wind( item.windMax, item.gustMax, forecast.windUnit ) },
		{ 'UV index',   number( item.uvMax ) },
		{ 'Daylight',   sun( item ) }
	})

	return title, text
end



--- Content of the tooltip of the header: where the data comes from.
--
-- @param (table) info - `provider`, `latitude`, `longitude`, `updated` and
--   `failure` (message of the last request, when it failed).
-- @return (string) Title.
-- @return (string) Markdown text.
function M.status( info )
	local text = columns({
		{ 'Provider',    info.provider },
		{ 'Coordinates', tooltip.escape( info.latitude .. ', ' .. info.longitude ) },
		{ 'Updated',     info.updated }
	})

	if info.failure then
		text = text .. '\n\n**' .. i18n( 'Error' ) .. '**\n' .. tooltip.escape( info.failure )
	end

	return i18n( 'Weather' ), text
end



--- Remove the tooltip of the screen.
function M.hide()
	if popup then
		popup:destroy( BASE.fadeDuration )
		popup, owner = nil, nil
	end
end



--- Give a meter a tooltip.
--
-- @param (string) name - Meter.
-- @param (function) content - Returns the title, or `nil`, and the Markdown
--   text. No text, no tooltip.
function M.bind( name, content )
	local target = meter( name )

	target:event( 'over', function()
		M.hide()

		local title, text = content()
		if not text then return end

		local options = { title = title or false }

		for key, value in pairs( BASE ) do
			options[ key ] = value
		end

		popup, owner = tooltip( text, options ), name
	end )

	-- the next meter may be entered before this one is left
	target:event( 'leave', function()
		if owner == name then
			M.hide()
		end
	end )

	target:update()
end


return M
