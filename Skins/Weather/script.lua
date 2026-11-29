require( 'math.utils' )

local glass = require( 'glass' )
local meter = require( 'meter' )
local depot = require( 'depot' )
local i18n  = require( 'i18n'  )

i18n.language()


local dp     = depot()
local reload = 500


-- Configuração única passada a todos os providers
local cfg = {
	latitude  = dp:get( 'latitude',   -22.8039 ),
	longitude = dp:get( 'longitude',  -43.3722 ),
	timezone  = dp:get( 'timezone',   'auto'   ),
	apikey    = dp:get( 'OWM_apikey', ''       ), -- openweathermap
	units     = dp:get( 'OWM_units',  'metric' ), -- openweathermap
	locale    = dp:get( 'locale',     'en'     ),
}


-- Escolha do provider ('openmeteo' | 'openweathermap')
local providerName = dp:get( 'provider', 'openmeteo' )
local Provider     = require( 'providers.' .. providerName )


-- Forward declaration
local gatherResults


-- Efeito acrílico
if dp:get( 'glass', true ) then
	glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })
end




function rain:init()
	upgrade( gatherResults() )
end



-- @param (int)   au - number accumulated Updates
-- @param (float) dt - number deltaTime
function rain:update( au, dt )
	if math.fmod( au, reload ) == 0 then
		upgrade( gatherResults() )
	end
end


upgrade = function( data )
	local function apply( name, prop, value )
		local m = meter( name )
		if m then m[ prop ]( m, value ):update() end
	end

	-- Clima atual
	if data[1] then
		apply( 'curTemp',  'text', math.round( data[1].feelsLike ) .. '°' )
		apply( 'curText',  'text', i18n( 'Feels like' ) )
	end

	-- Dias
	for index, item in ipairs( data ) do
		apply( 'tempH'    .. index, 'text',  math.round( item.max ) .. '°' )
		apply( 'tempL'    .. index, 'text',  math.round( item.min ) .. '°' )
		apply( 'week-day' .. index, 'text',  i18n( item.weekDayName ) )
		apply( 'phrase'   .. index, 'text',  i18n( item.text ) )
		apply( 'icon'     .. index, 'image', i18n( item.icon ) )
	end
end


gatherResults = function()
	local ok, result = pcall( Provider.fetch, cfg )
	if not ok then
		print( '[RainJIT-Weather] provider error: '.. tostring( result ))
		return {}
	end
	return result
end
