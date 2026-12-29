--- Finance-Market: quotes of the followed assets and their last month.
-- Each asset is read from its source, Yahoo Finance when it names none (see
-- `lua/sources`). One more request to the TradingView scanner gives the market
-- status of all the assets. The mouse over a row shows its details in a tooltip,
-- a click opens its page.
--
-- @author F4Jonatas
-- @license GPL v2.0 License

require( 'math.utils' )

local fetch   = require( 'fetch.promise' )
local json    = require( 'json' )
local meter   = require( 'meter' )
local line    = require( 'meter.chart.line' )
local timer   = require( 'timer' )
local utf8    = require( 'string.utf8' )
local tooltip = require( 'tooltip' )
local assets  = require( 'assets' )
local glass   = require( 'glass' )


-- where an asset can be read from, by the `source` of `assets`
local SOURCES = {
	yahoo = require( 'sources.yahoo' ),
	cnbc  = require( 'sources.cnbc' )
}

local SCAN = 'https://scanner.tradingview.com/global/scan'

-- icon and color of each `current_session` of TradingView, `market` has none.
-- Sun and moon are glyphs of Segoe Fluent Icons, which has no snowflake
local SESSIONS = {
	pre_market     = { utf8.char( 0xE706 ), '240,160,60'  },
	post_market    = { utf8.char( 0xE708 ), '130,150,235' },
	out_of_session = { utf8.char( 0xE708 ), '130,150,235' },
	holiday        = { utf8.char( 0x2744 ), '110,200,240' }
}

local UP    = rain:var( 'COLOR_UP' )
local DOWN  = rain:var( 'COLOR_DOWN' )
local MUTED = rain:var( 'COLOR_MUTED' )

local VISIBLE = rain:var( 'VISIBLE' )
local STEP    = rain:var( 'ROW_H' ) + rain:var( 'GAP' )
local SPARK_W = rain:var( 'SPARK_W' )
-- the line is drawn inside the meter, its lowest point is not cut
local SPARK_H = rain:var( 'SPARK_H' ) - 2
local WHITE   = '255,255,255'
-- the price line until its first quote, fading from the left
local STROKE  = '180 | 235,235,235,60 ; 0.0 | 235,235,235,255 ; 1.0'

-- details of a row, colors are `0xRRGGBBAA`
local TIP = {
	font            = 'Segoe UI',
	fontSize        = 10,
	titleFontSize   = 11,
	textColor       = 0xF5F5F5FF,
	backgroundColor = 0x141414F5,
	borderColor     = 0xFFFFFF30,
	radius          = 8,
	margin          = 12,
	fadeDuration    = 120
}

local rows    = {}
local loading = false
-- rows of the list above the visible area
local first   = 0
local status, promise, scan
-- tooltip of the details and the row it is showing
local popup, opened
-- the background meter, the two gradients of its glow and whether it is red
local background, GLOW, GLOW_DOWN
local reddened = false



glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })




--- Format a number without sign, in the Brazilian format: `166.996,88`.
local function number( value, decimals )
	local text = ( '%.' .. decimals .. 'f' ):format( math.abs( value ))
	local whole, fraction = text:match( '^(%d+)%.?(%d*)$' )

	whole = whole:reverse():gsub( '(%d%d%d)', '%1.' ):reverse():gsub( '^%.', '' )
	return fraction == '' and whole or whole .. ',' .. fraction
end


--- Scale the closes of the period to 0..100, as the chart starts at zero. The
-- value where the period started is the first point and the reference line.
--
-- @return (table) Values of the period
-- @return (number) Start of the period in the same scale
local function normalize( closes, start )
	local values = { start }

	for _, value in ipairs( closes ) do
		-- missing days come as `json.null`
		if type( value ) == 'number' then
			values[ #values + 1 ] = value
		end
	end

	local low, high = math.minimo( values, start ), math.maximo( values, start )

	if #values < 2 or low == high then
		return { 1, 1 }, 1
	end

	for index, value in ipairs( values ) do
		values[ index ] = ( value - low ) / ( high - low ) * 100
	end

	return values, ( start - low ) / ( high - low ) * 100
end


--- Gradient of the price line, from left to right: one stop for each value,
-- colored by its side of the start of the period.
local function trend( values, start )
	local stops = {}

	for index, value in ipairs( values ) do
		local color = value > start and UP or value < start and DOWN or WHITE
		stops[ index ] = ( '%s ; %.4f' ):format( color, ( index - 1 ) / ( #values - 1 ))
	end

	return '180 | ' .. table.concat( stops, ' | ' )
end


local function render( row, quote )
	local asset  = row.asset
	local change = quote.price - quote.previous
	local pct    = math.round( change / quote.previous * 100, 2 )

	local sign, color = '', MUTED

	if pct > 0 then
		sign, color = '+', UP

	elseif pct < 0 then
		sign, color = '-', DOWN
	end

	row.price:text( asset.currency .. number( quote.price, asset.decimals )):update()
	row.change:text( sign .. number( change, asset.decimals ) .. '   ' .. sign .. number( pct, 2 ) .. '%' )
		:fontcolor( color )
		:update()

	local values, start = normalize( quote.closes, quote.start )
	local level = {}

	for index = 1, #values do
		level[ index ] = start
	end

	row.chart.series[1].data = level
	row.chart.series[2].data = values
	row.chart.points  = #values
	row.chart.spacing = SPARK_W / ( #values - 1 )
	row.trend:strokecolor( trend( values, start ))
	row.chart:update()

	row.quote  = quote
	row.loaded = true
end


--- Text of the details of an asset, what the source does not answer is left out.
local function details( asset, quote )
	local lines = {}

	local function add( text )
		lines[ #lines + 1 ] = text
	end

	local function money( value )
		return asset.currency .. number( value, asset.decimals )
	end

	local function range( label, low, high )
		if type( low ) == 'number' and type( high ) == 'number' then
			add( label .. ': ' .. money( low ) .. '  to  ' .. money( high ))
		end
	end

	if quote.traded then
		local exchange = type( quote.exchange ) == 'string' and quote.exchange .. ', ' or ''
		add( exchange .. 'last trade ' .. quote.traded )
		add( '' )
	end

	range( 'Day', quote.low, quote.high )
	range( '52 weeks', quote.yearLow, quote.yearHigh )

	-- indexes and currencies have no volume
	if type( quote.volume ) == 'number' and quote.volume > 0 then
		add( 'Volume: ' .. number( quote.volume, 0 ))
	end

	add( 'Previous close: ' .. money( quote.previous ))

	local month = math.round(( quote.price - quote.start ) / quote.start * 100, 2 )
	add( 'Month: ' .. ( month > 0 and '+' or month < 0 and '-' or '' ) .. number( month, 2 ) .. '%' )

	return table.concat( lines, '\n' )
end


--- Turn the glow of the background red or back to its default.
local function tint( down )
	if down == reddened then
		return
	end

	reddened = down
	background:option( 'glow', down and GLOW_DOWN or GLOW ):update()
	rain:bang( 'redraw' )
end


local function hide()
	if opened then
		popup:hide()
		opened = nil
		tint( false )
	end
end


--- Show the details of a row next to the cursor, once it has a quote.
local function show( row )
	local quote = row.quote

	if not quote then
		return
	end

	local text = details( row.asset, quote )
	TIP.title = type( quote.name ) == 'string' and quote.name or row.asset.name

	if popup then
		popup:update( text, TIP )
	else
		popup = tooltip( text, TIP )
	end

	opened = row
	tint( quote.price < quote.previous )
end


--- Set the market status icons from the response of the scanner. Without it the
-- icons are hidden.
local function sessions( response )
	local found = {}
	local data, err

	if response.ok then
		data, err = response:json()
	else
		err = 'HTTP ' .. response.status .. ' ' .. response.error
	end

	if data and type( data.data ) == 'table' then
		for _, item in ipairs( data.data ) do
			found[ item.s ] = item.d[1]
		end

	else
		print.warn( '[Finance-Market] market status: ' .. ( err or 'no data' ))
	end

	for _, row in ipairs( rows ) do
		local icon = SESSIONS[ found[ row.asset.market ]]

		if icon then
			row.session:text( icon[1] ):fontcolor( icon[2] ):update()
		else
			row.session:text( '' ):update()
		end
	end
end


--- Called once, with the responses of each asset in the order of `assets`,
-- followed by the one of the scanner.
local function onQuotes( list )
	local failed, last = 0, 0

	for _, row in ipairs( rows ) do
		local from = last + 1
		last = last + #row.urls

		local quote, err = row.source.read( unpack( list, from, last ))

		if quote then
			render( row, quote )

		else
			failed = failed + 1
			print.warn( '[Finance-Market] ' .. row.asset.symbol .. ': ' .. err )

			-- a row that already has values keeps them
			if not row.loaded then
				row.price:text( '-' ):update()
			end
		end
	end

	sessions( list[ last + 1 ])

	local text = 'Updated ' .. os.date( '%H:%M' )

	if failed > 0 then
		text = text .. ' (' .. failed .. ' failed)'
	end

	status:text( text ):update()
	loading = false
	rain:bang( 'redraw' )
end


local function refresh()
	if loading then
		return
	end

	loading = true

	for _, row in ipairs( rows ) do
		for _, url in ipairs( row.urls ) do
			promise( url, { timeout = 15000 })
		end
	end

	promise( SCAN, {
		method  = 'POST',
		headers = { ['Content-Type'] = 'application/json' },
		body    = scan,
		timeout = 15000
	})
end


--- Move the list one row for each notch of the mouse wheel, up to its ends.
local function scroll( _, event )
	local step   = event.type == 'wheeldown' and 1 or -1
	local target = math.max( 0, math.min( #rows - VISIBLE, first + step ))

	if target == first then
		return
	end

	hide()
	first = target
	rain:bang( 'setVariable', 'SCROLL', first * STEP )
	rain:bang( 'updateMeterGroup', 'rows' )
	rain:bang( 'redraw' )
end


local function create( index, asset )
	local card   = meter( 'row' .. index )
	local rgb    = asset.color
	local source = SOURCES[ asset.source or 'yahoo' ]

	assert( source, 'unknown source of ' .. asset.ticker )

	card:shape( 2 ):rgradient( '-29,20,0,0,50,26 | ' .. rgb .. ',95 ; 0.0 | ' .. rgb .. ',0 ; 1.0' )
	card:shape( 3 ):fill( rgb )
	card:event( 'leftup', function()
		rain:bang( source.page( asset.symbol ))
	end )
	card:event( 'over', function()
		show( rows[ index ])
	end )
	card:event( 'leave', function()
		if opened == rows[ index ] then
			hide()
		end
	end )
	card:update()

	meter( 'badge'  .. index ):text( asset.badge  ):update()
	meter( 'ticker' .. index ):text( asset.ticker ):update()
	meter( 'name'   .. index ):text( asset.name   ):update()

	rows[ index ] = {
		asset   = asset,
		source  = source,
		urls    = source.urls( asset.symbol ),
		price   = meter( 'price'   .. index ),
		change  = meter( 'change'  .. index ),
		session = meter( 'session' .. index ),
		chart   = line({
			meter  = meter( 'spark' .. index ),
			width  = SPARK_W,
			height = SPARK_H,
			points = 2,
			yAxis  = false,
			series = {
				-- start of the period, drawn first to stay behind the price
				{
					data        = { 1, 1 },
					strokewidth = 0.5,
					strokecolor = WHITE
				},
				{
					data        = { 1, 1 },
					strokewidth = 1,
					strokecolor = STROKE
				}
			}
		})
	}

	-- shape of the price line, after the base shape and the reference line. Read
	-- after the chart is built, as it changes the geometry of the shape
	rows[ index ].trend = meter( 'spark' .. index ):shape( 3 )
end


function rain:init()
	for index, asset in ipairs( assets ) do
		create( index, asset )
	end

	-- the size of the scrollbar thumb follows the number of assets
	rain:bang( 'setVariable', 'ROWS', #rows )
	rain:bang( 'updateMeterGroup', 'rows' )

	status = meter( 'status' )
	status:event( 'leftup', refresh ):update()

	-- the background covers the whole skin, no other meter takes the wheel
	background = meter( 'background' )
	background:event( 'wheelup wheeldown', scroll ):update()
	GLOW, GLOW_DOWN = background:option( 'glow' ), background:option( 'glowDown' )

	rain:bang( 'redraw' )

	local tickers = {}

	for index, asset in ipairs( assets ) do
		tickers[ index ] = asset.market
	end

	scan = json.encode({ symbols = { tickers = tickers }, columns = { 'current_session' } })

	promise = fetch.promiseAll( onQuotes )
	refresh()

	-- minutes between refreshes do not need a high resolution timer
	timer.precision = 'system'
	timer.every( rain:var( 'REFRESH' ) * 1000, refresh ):play()
end
