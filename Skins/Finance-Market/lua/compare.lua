--- Finance-Market, comparison variant: relative performance of some assets.
-- Every series is 100 on the first day of the chosen period. The daily history
-- comes from Yahoo Finance, from B3 (IFIX) and from Banco Central (PTAX). The
-- first load asks for five years, the next ones only for the last months.
--
-- A click on the legend hides or shows a series, and the mouse over the chart
-- shows the values of the nearest day.
--
-- @author F4Jonatas
-- @license GPL v2.0 License

local fetch = require( 'fetch.promise' )
local meter  = require( 'meter' )
local line   = require( 'meter.chart.line' )
local timer  = require( 'timer' )
local hotkey = require( 'hotkey' )
local glass  = require( 'glass' )


local YAHOO = 'https://query1.finance.yahoo.com/v8/finance/chart/%s?range=%s&interval=1d'
local B3    = 'https://sistemaswebb3-listados.b3.com.br/indexStatisticsProxy/IndexCall/GetPortfolioDay/%s'
local PTAX  = 'https://olinda.bcb.gov.br/olinda/servico/PTAX/versao/v1/odata/CotacaoDolarPeriodo'
	.. '(dataInicial=@a,dataFinalCotacao=@b)?@a=\'%s\'&@b=\'%s\'&$format=json'

-- `yahoo`, `b3` or `ptax` is where the series comes from
local SERIES = {
	{ name = 'Ibovespa',    color = '59,130,246',  yahoo = '%5EBVSP',   on = true },
	{ name = 'MXRF11',      color = '232,100,54',  yahoo = 'MXRF11.SA', on = true },
	{ name = 'IFIX',        color = '32,170,128',  b3    = 'IFIX',      on = true },
	{ name = 'Dollar PTAX', color = '214,152,28',  ptax  = true,        on = true },
	{ name = 'S&P 500',     color = '226,86,146',  yahoo = '%5EGSPC',   on = true },
	{ name = 'Nasdaq',      color = '100,180,72',  yahoo = '%5EIXIC',   on = false },
	{ name = 'Brent',       color = '156,118,230', yahoo = 'BZ=F',      on = false },
	{ name = 'WTI',         color = '186,122,78',  yahoo = 'CL=F',      on = false }
}

-- months of each period button
local PERIODS = { 1, 3, 6, 12, 60 }

-- days of the history, five years
local HISTORY = 5 * 365 + 2
-- days asked again once a series has its history
local RECENT = 90
-- most points drawn, a long period is sampled
local MAX_POINTS = 400
-- most vertical lines of the grid, one date below each
local MAX_DATES = 6

local WIDTH   = rain:var( 'WIDTH' )
local CHART_X = rain:var( 'CHART_X' )
local CHART_Y = rain:var( 'CHART_Y' )
local CHART_W = rain:var( 'CHART_W' )
local CHART_H = rain:var( 'CHART_H' )
local TIP_W   = rain:var( 'TIP_W' )

local TEXT  = rain:var( 'COLOR_TEXT' )
local EMPTY = 'Rectangle 0,0,0,0 | StrokeWidth 0'

local period  = 4
local loading = false
local pending, promise, chart, status
-- days of the chosen period by the position of the point, and for each series its
-- values as read (`raw`) and in base 100 (`scaled`)
local view = { days = {}, raw = {}, scaled = {} }

-- pointer over the chart: last position, listener and point being shown
local mouse = {}
local listener, tracking, shown



glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })




--- Days since 1970-01-01 of a date. Days and months may overflow.
local function dayNumber( year, month, day )
	while month < 1 do
		year, month = year - 1, month + 12
	end

	if month <= 2 then
		year, month = year - 1, month + 12
	end

	return 365 * year + math.floor( year / 4 ) - math.floor( year / 100 ) + math.floor( year / 400 )
		+ math.floor(( 153 * ( month - 3 ) + 2 ) / 5 ) + day - 719469
end


local function date( day, format )
	return os.date( '!' .. format, day * 86400 )
end


local function today()
	local now = os.date( '*t' )
	return dayNumber( now.year, now.month, now.day )
end


--- Format a positive number in the Brazilian format: `166.996,88`.
local function number( value, decimals )
	local text = ( '%.' .. decimals .. 'f' ):format( value )
	local whole, fraction = text:match( '^(%d+)%.?(%d*)$' )

	whole = whole:reverse():gsub( '(%d%d%d)', '%1.' ):reverse():gsub( '^%.', '' )
	return fraction == '' and whole or whole .. ',' .. fraction
end


local function base64( text )
	local ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
	local out = {}

	for index = 1, #text, 3 do
		local a, b, c = text:byte( index, index + 2 )
		local bits = a * 65536 + ( b or 0 ) * 256 + ( c or 0 )
		local used = c and 4 or b and 3 or 2

		for position = 1, 4 do
			if position <= used then
				local value = math.floor( bits / 64 ^ ( 4 - position )) % 64 + 1
				out[ #out + 1 ] = ALPHABET:sub( value, value )

			else
				out[ #out + 1 ] = '='
			end
		end
	end

	return table.concat( out )
end



--- The readers put the closes of a response in `days`, by day number.
local function readYahoo( data, days )
	local result = data.chart.result[1]
	local offset = result.meta.gmtoffset
	local closes = result.indicators.quote[1].close

	for index, time in ipairs( result.timestamp ) do
		if type( closes[ index ]) == 'number' then
			-- the two hours keep a midnight of daylight saving time on its day
			days[ math.floor(( time + offset + 7200 ) / 86400 )] = closes[ index ]
		end
	end
end


-- a row for each day of the month, a column for each month
local function readB3( data, days, year )
	for _, row in ipairs( data.results ) do
		for month = 1, 12 do
			local text = row[ 'rateValue' .. month ]

			if type( text ) == 'string' then
				local value = tonumber(( text:gsub( '%.', '' ):gsub( ',', '.' )))

				if value then
					days[ dayNumber( year, month, row.day )] = value
				end
			end
		end
	end
end


local function readPtax( data, days )
	for _, item in ipairs( data.value ) do
		local year, month, day = item.dataHoraCotacao:match( '^(%d+)-(%d+)-(%d+)' )

		if year and type( item.cotacaoVenda ) == 'number' then
			days[ dayNumber( tonumber( year ), tonumber( month ), tonumber( day ))] = item.cotacaoVenda
		end
	end
end



--- Requests of a series: its whole history the first time, then the last months.
local function requestsOf( serie, now )
	local from = now - ( serie.loaded and RECENT or HISTORY )

	if serie.yahoo then
		return {{ url = YAHOO:format( serie.yahoo, serie.loaded and '3mo' or '5y' ), read = readYahoo }}
	end

	if serie.ptax then
		return {{ url = PTAX:format( date( from, '%m-%d-%Y' ), date( now, '%m-%d-%Y' )), read = readPtax }}
	end

	local list = {}

	for year = tonumber( date( from, '%Y' )), tonumber( date( now, '%Y' )) do
		local query = '{"language":"pt-br","index":"' .. serie.b3 .. '","year":"' .. year .. '"}'
		list[ #list + 1 ] = { url = B3:format( base64( query )), read = readB3, year = year }
	end

	return list
end


--- Put a response in the history of its series.
-- @return (string|nil) Message when it could not be read
local function read( request, response )
	if not response.ok then
		return 'HTTP ' .. response.status .. ' ' .. response.error
	end

	local data, err = response:json()

	if not data then
		return err or 'no data'
	end

	if not pcall( request.read, data, request.serie.days, request.year ) then
		return 'unexpected answer'
	end
end



--- Sorted days with a value in any series, without weekends.
local function axisOf( first )
	local seen, axis = {}, {}

	for _, serie in ipairs( SERIES ) do
		for day in pairs( serie.days ) do
			-- 1970-01-01 was a Thursday, 0 is Sunday
			local weekday = ( day + 4 ) % 7

			if day >= first and not seen[ day ] and weekday ~= 0 and weekday ~= 6 then
				seen[ day ] = true
				axis[ #axis + 1 ] = day
			end
		end
	end

	table.sort( axis )
	return axis
end


--- Values of a series on each day of the axis, a day without one repeats the
-- last value.
local function fill( serie, axis )
	local values, last = {}, nil

	for index, day in ipairs( axis ) do
		last = serie.days[ day ] or last
		values[ index ] = last
	end

	return values
end


--- Build the points of the chosen period, in base 100.
-- @return (table) Values of each series, an empty one when hidden
local function buildView()
	local axis = axisOf( today() - HISTORY )
	local data = {}

	view = { days = {}, raw = {}, scaled = data }

	if #axis == 0 then
		return data
	end


	local last  = axis[ #axis ]
	local from  = dayNumber( tonumber( date( last, '%Y' )), tonumber( date( last, '%m' )) - PERIODS[ period ], tonumber( date( last, '%d' )))
	local start = 1

	while start < #axis and axis[ start ] < from do
		start = start + 1
	end


	local length = #axis - start + 1
	local count  = math.min( MAX_POINTS, length )
	local picked = {}

	for point = 1, count do
		local position = count > 1 and math.floor(( point - 1 ) * ( length - 1 ) / ( count - 1 ) + 0.5 ) or 0
		picked[ point ]   = start + position
		view.days[ point ] = axis[ start + position ]
	end


	for index, serie in ipairs( SERIES ) do
		data[ index ] = {}

		local values = fill( serie, axis )
		local base

		-- the first value of the period, a series that starts later has its own
		for position = start, #axis do
			base = base or values[ position ]
		end

		if serie.on and base then
			view.raw[ index ] = {}

			for point, position in ipairs( picked ) do
				local value = values[ position ]

				view.raw[ index ][ point ] = value
				data[ index ][ point ]     = ( value or base ) / base * 100
			end
		end
	end

	return data
end


--- Round limits of the scale, with at most eight intervals between them.
local function limits( data )
	local low, high

	for _, values in ipairs( data ) do
		for _, value in ipairs( values ) do
			low  = math.min( low or value, value )
			high = math.max( high or value, value )
		end
	end

	if not low then
		return 80, 120, 10
	end

	local step = 1000

	for _, size in ipairs({ 1, 2, 5, 10, 20, 25, 50, 100, 200, 500 }) do
		if ( high - low ) / size <= 6 then
			step = size
			break
		end
	end

	local min = math.floor( low / step ) * step
	local max = math.ceil( high / step ) * step

	return min, max > min and max or min + step, step
end



local function hideTip()
	if not shown then
		return
	end

	shown = nil
	meter( 'guide' ):hide()
	meter( 'tip' ):hide()
	meter( 'tipDate' ):hide()

	for index = 1, #SERIES do
		meter( 'tipRow' .. index ):hide()
	end

	rain:bang( 'redraw' )
end


--- Show the guide line and the box with the values of a point.
local function showTip( point, pointX )
	local left = CHART_X + pointX
	local x    = left + 10 + TIP_W > WIDTH - 4 and left - 10 - TIP_W or left + 10
	local y    = CHART_Y + 6
	local tip  = meter( 'tip' )
	local rows = 0

	for index, serie in ipairs( SERIES ) do
		local row   = meter( 'tipRow' .. index )
		local value = view.raw[ index ] and view.raw[ index ][ point ]

		if value then
			rows = rows + 1

			row:text( serie.name .. ': ' .. number( view.scaled[ index ][ point ], 1 ) .. '   (' .. number( value, 2 ) .. ')' )
			row.meter:left( x + 22 )
			row.meter:top( y + 28 + ( rows - 1 ) * 15 )
			row:update()
			row:show()

			tip:option( 'shape' .. ( rows + 1 ),
				'Rectangle 10,' .. ( 27 + ( rows - 1 ) * 15 ) .. ',8,2 | Fill Color ' .. serie.color .. ' | StrokeWidth 0' )

		else
			row:hide()
		end
	end

	for index = rows + 1, #SERIES do
		tip:option( 'shape' .. ( index + 1 ), EMPTY )
	end

	tip:option( 'shape', 'Rectangle 0.5,0.5,' .. ( TIP_W - 1 ) .. ',' .. ( 28 + rows * 15 )
		.. ',8 | Fill Color 20,20,20,245 | StrokeWidth 1 | Stroke Color 255,255,255,48' )
	tip.meter:left( x )
	tip:update()
	tip:show()

	local title = meter( 'tipDate' )
	title:text( date( view.days[ point ], '%d/%m/%Y' ))
	title.meter:left( x + 10 )
	title.meter:top( y + 12 )
	title:update()
	title:show()

	local guide = meter( 'guide' )
	guide.meter:left( left )
	guide:update()
	guide:show()

	shown = point
	rain:bang( 'redraw' )
end


local function leave()
	if listener then
		listener:remove()
		listener = nil
	end

	tracking:cancel()
	mouse.x = nil
	hideTip()
end


--- Listen to the mouse while it is over the chart. The callback runs inside the
-- system hook, so it only takes note; the `tracking` timer does the work.
local function enter()
	if listener then
		return
	end

	listener = assert( hotkey.mouse({
		on       = 'move',
		focus    = false,
		callback = function( event )
			mouse.x, mouse.y = event.x, event.y
		end
	}))

	tracking:play()
end


local function track()
	if not mouse.x then
		return
	end

	local rect = rain:getRect()

	if not rect then
		return
	end

	-- the window is larger or smaller than the skin when Windows or Rainmeter scale it
	local scale = rect.w / WIDTH
	local x, y  = ( mouse.x - rect.x ) / scale, ( mouse.y - rect.y ) / scale
	mouse.x = nil

	if x < CHART_X or x > CHART_X + CHART_W or y < CHART_Y or y > CHART_Y + CHART_H then
		leave()
		return
	end

	local point, pointX = chart:indexAt( x - CHART_X )

	if point and view.days[ point ] and point ~= shown then
		showTip( point, pointX )
	end
end



--- Draw the chosen period: buttons, legend, lines, grid and labels.
local function render()
	hideTip()

	for index = 1, #PERIODS do
		local selected = index == period

		meter( 'period' .. index ):fill( selected and '236,240,248,255' or '0,0,0,1' ):update()
		meter( 'periodText' .. index ):fontcolor( selected and '30,30,34' or TEXT ):update()
	end

	for index, serie in ipairs( SERIES ) do
		meter( 'legendMark' .. index ):fill( serie.color .. ( serie.on and ',255' or ',70' )):update()
		meter( 'legend' .. index ):fontcolor( serie.on and TEXT or '120,120,120,150' ):update()
	end


	local data = buildView()
	local min, max, step = limits( data )
	local count = #view.days
	local every = math.max( 1, math.ceil( count / MAX_DATES ))
	local lines = math.floor(( max - min ) / step + 0.5 ) + 1

	chart.min, chart.max = min, max
	chart.grid = { color = '255,255,255,22', x = { stepSize = every }, y = { count = lines }}
	chart:setData( data )


	for index = 1, 9 do
		local label = meter( 'scale' .. index )
		local value = min + ( index - 1 ) * step

		if index <= lines and count > 0 then
			label:text( value )
			label.meter:top( CHART_Y + CHART_H * ( 1 - ( value - min ) / ( max - min )))
			label:update()
			label:show()

		else
			label:hide()
		end
	end

	-- on the vertical lines of the grid, from the newest day
	for index = 1, MAX_DATES do
		local label = meter( 'date' .. index )
		local point = count - ( index - 1 ) * every

		if point >= 1 then
			label:text( date( view.days[ point ], PERIODS[ period ] <= 6 and '%d/%m' or '%m/%Y' ))
			label.meter:left( CHART_X + ( point - 1 ) * chart.spacing )
			label:update()
			label:show()

		else
			label:hide()
		end
	end

	rain:bang( 'redraw' )
end



--- Called once, with the responses in the order of `pending`.
local function onHistory( list )
	local failed = {}

	for index, request in ipairs( pending ) do
		local err = read( request, list[ index ])

		if err then
			failed[ request.serie ] = err
		end
	end

	local total = 0

	for _, serie in ipairs( SERIES ) do
		if failed[ serie ] then
			total = total + 1
			print.warn( '[Finance-Market] ' .. serie.name .. ': ' .. failed[ serie ])

		elseif next( serie.days ) then
			serie.loaded = true
		end
	end

	local text = 'Updated ' .. os.date( '%H:%M' )

	if total > 0 then
		text = text .. ' (' .. total .. ' failed)'
	end

	status:text( text ):update()
	loading = false
	render()
end


local function refresh()
	if loading then
		return
	end

	loading = true
	pending = {}

	local now = today()

	for _, serie in ipairs( SERIES ) do
		for _, request in ipairs( requestsOf( serie, now )) do
			request.serie = serie
			pending[ #pending + 1 ] = request
		end
	end

	for _, request in ipairs( pending ) do
		promise( request.url, { timeout = 30000 })
	end
end



function rain:init()
	local series = {}

	for index, serie in ipairs( SERIES ) do
		serie.days    = {}
		series[ index ] = { data = { 0, 0 }, strokewidth = 1.25, strokecolor = serie.color }

		local legend = meter( 'legend' .. index )
		legend:text( serie.name ):update()
		legend:event( 'leftup', function()
			serie.on = not serie.on
			render()
		end )
	end

	chart = line({
		meter  = meter( 'chart' ),
		width  = CHART_W,
		height = CHART_H,
		points = 2,
		yAxis  = false,
		grid   = true,
		series = series
	})

	-- a miter join grows spikes on the turns of a daily line. The series come
	-- after the base shape and the grid
	for index = 1, #SERIES do
		meter( 'chart' ):shape( index + 2 ):strokelinejoin( 'round' )
	end

	for index = 1, #PERIODS do
		meter( 'period' .. index ):event( 'leftup', function()
			period = index
			render()
		end )
	end

	timer.precision = 'system'
	tracking = timer.every( 30, track )

	meter( 'chart' ):event( 'over', enter )
	meter( 'chart' ):event( 'leave', leave )

	status = meter( 'status' )
	status:event( 'leftup', refresh ):update()

	render()

	promise = fetch.promiseAll( onHistory )
	refresh()

	timer.every( rain:var( 'REFRESH' ) * 1000, refresh ):play()
end
