--- RainJIT-Weather main script.
-- Fetches weather data from the configured provider and updates the skin meters.
-- Weather data is provided by third parties under their own licenses;
-- see NOTICE.md for attribution and license details.
-- @script script
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License

require( 'math.utils' )

local glass = require( 'glass' )
local meter = require( 'meter' )
local depot = require( 'depot' )
local i18n  = require( 'i18n'  )
local menu  = require( 'menu.popupmenu' )
local tips  = require( 'tips'  )

i18n.language()


local dp = depot()

--- Refresh interval, in accumulated updates.
local reload = 500


--- Single configuration table passed to every provider.
-- @table cfg
-- @field latitude  Location latitude.
-- @field longitude Location longitude.
-- @field timezone  Timezone name or 'auto'.
-- @field apikey    OpenWeatherMap API key.
-- @field units     OpenWeatherMap units ('metric' | 'imperial' | 'standard').
-- @field locale    Language code sent to the provider.
local cfg = {
	latitude  = dp:get( 'latitude',   -22.8039 ),
	longitude = dp:get( 'longitude',  -43.3722 ),
	timezone  = dp:get( 'timezone',   'auto'   ),
	apikey    = dp:get( 'OWM_apikey', ''       ), -- openweathermap
	units     = dp:get( 'OWM_units',  'metric' ), -- openweathermap
	locale    = dp:get( 'locale',     i18n.locale == 'pt-br' and 'pt_br' or 'en' ),
}


--- Provider selection ('openmeteo' | 'openweathermap').
local providerName = dp:get( 'provider', 'openmeteo' )
local Provider     = require( 'providers.' .. providerName )


-- Forward declaration
local gatherResults


-- last results, time of the last one and message of the last failed request
local forecast, updated, failure


-- Acrylic effect
if dp:get( 'glass', true ) then
	glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })
end




--- Displays the data attribution required by the provider license.
-- Open-Meteo (CC BY 4.0) and OpenWeather (CC BY-SA 4.0 / ODbL) require
-- visible credit next to the displayed data, a link to the source and
-- an indication of the changes made to the data.
-- @local
local function attribution()
	local info = Provider.attribution
	if not info then return end

	rain:var( 'ATTRIBUTION_URL', info.url )

	local m = meter( 'attribution' )
	if m then m:text( info.text ):update() end

	tips.bind( 'attribution', function()
		return nil, info.note
	end )
end



--- Gives each area of the skin its tooltip.
-- @local
local function tooltips()
	tips.bind( 'hoverTitle', function()
		return tips.status({
			provider  = Provider.title,
			latitude  = cfg.latitude,
			longitude = cfg.longitude,
			updated   = updated,
			failure   = failure
		})
	end )

	tips.bind( 'hoverNow', function()
		return tips.now( forecast )
	end )

	for index = 1, 4 do
		tips.bind( 'hoverDay' .. index, function()
			return tips.day( forecast, index )
		end )
	end
end




--- Called once when the skin is fully loaded.
function rain:init()
	attribution()
	tooltips()
	upgrade( gatherResults() )
end



--- Called on every skin update.
-- @param int    au Accumulated updates.
-- @param number dt Delta time in seconds.
function rain:update( au, dt )
	if math.fmod( au, reload ) == 0 then
		upgrade( gatherResults() )
	end
end


--- Applies the provider results to the skin meters.
-- @param table data List of day entries (index 1 = today).
upgrade = function( data )
	-- Sets a meter property and redraws it.
	local function apply( name, prop, value )
		local m = meter( name )
		if m then m[ prop ]( m, value ):update() end
	end

	-- Current weather
	if data[1] then
		apply( 'curTemp',  'text', math.round( data[1].feelsLike ) .. '°' )
		apply( 'curText',  'text', i18n( 'Feels like' ) )
	end

	-- Days
	for index, item in ipairs( data ) do
		apply( 'tempH'    .. index, 'text',  math.round( item.max ) .. '°' )
		apply( 'tempL'    .. index, 'text',  math.round( item.min ) .. '°' )
		apply( 'week-day' .. index, 'text',  i18n( item.weekDayName ) )
		apply( 'phrase'   .. index, 'text',  i18n( item.text ) )
		apply( 'icon'     .. index, 'image', item.icon )
	end
end


--- Runs the provider fetch in protected mode.
-- @return table Provider results, or an empty table on error.
gatherResults = function()
	local ok, result = pcall( Provider.fetch, cfg )
	if not ok then
		print( '[RainJIT-Weather] provider error: '.. tostring( result ))
		-- without the file and line added by `error`
		failure = ( tostring( result ):gsub( '^.-:%d+: ', '' ))
		return {}
	end

	forecast = result
	updated  = os.date( '%H:%M' )
	failure  = nil
	return result
end




function openMenu()
	local openmeteoCheck   = providerName == 'openmeteo'      and '◉' or '○'
	local openweatherCheck = providerName == 'openweathermap' and '◉' or '○'

	local menuProvider = menu()
		:add( 'Open-Meteo\t'.. openmeteoCheck, function()
			dp:set( 'provider', 'openmeteo' )
			rain:bang( '!refresh' )
		end)

		:add( 'Open Weather\t'.. openweatherCheck, function()
			dp:set( 'provider', 'openweathermap' )
			rain:bang( '!refresh' )
		end)


	menu( rain.hwnd )
		:sub( menuProvider, 'Provider' )
		:add( '---' )
		:add( 'Restart Skin', function() rain:bang( '!refresh'  ) end )
		:add( 'Default Menu', function() rain:bang( '!skinMenu' ) end )
		:show()
end
