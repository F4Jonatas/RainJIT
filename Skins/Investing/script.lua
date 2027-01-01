--- Investing: quotes of the followed assets and their last month.
-- Each asset is read from its source, Yahoo Finance when it names none (see
-- `lua/sources`). One more request to the TradingView scanner gives the market
-- status of all the assets. The mouse over a row shows its details and its
-- latest news of TradingView in a tooltip, a click opens its page. The mouse can
-- move into the tooltip, where a click on a headline opens its story.
--
-- @author F4Jonatas
-- @license GPL v2.0 License

require( 'math.utils' )

local fetch   = require( 'fetch.promise'    )
local json    = require( 'json'             )
local meter   = require( 'meter'            )
local line    = require( 'meter.chart.line' )
local timer   = require( 'timer'            )
local utf8    = require( 'string.utf8'      )
local tooltip = require( 'tooltip'          )
local assets  = require( 'assets'           )
local glass   = require( 'glass'            )


-- where an asset can be read from, by the `source` of `assets`
local SOURCES = {
	yahoo = require( 'sources.yahoo' ),
	cnbc  = require( 'sources.cnbc'  )
}

local SCAN = 'https://scanner.tradingview.com/global/scan'

-- news of a `market` of TradingView, in Portuguese
local NEWS = 'https://news-mediator.tradingview.com/public/view/v1/symbol'
	.. '?filter=lang%%3Apt&filter=symbol%%3A%s&client=landing&streaming=false'

-- site of the story pages, a news item has its path
local STORIES = 'https://br.tradingview.com'

-- headlines shown in the details, and seconds before asking for them again
local NEWS_COUNT = 3
local NEWS_AGE   = 300

-- icon and color of each `current_session` of TradingView, `market` has none.
-- Sun and moon are glyphs of Segoe Fluent Icons, which has no snowflake
local SESSIONS = {
	pre_market     = { utf8.char( 0xE706 ), '240,160,60'  },
	post_market    = { utf8.char( 0xE708 ), '130,150,235' },
	out_of_session = { utf8.char( 0xE708 ), '130,150,235' },
	holiday        = { utf8.char( 0x2744 ), '110,200,240' }
}

local UP    = rain:var( 'COLOR_UP'    )
local DOWN  = rain:var( 'COLOR_DOWN'  )
local MUTED = rain:var( 'COLOR_MUTED' )

local VISIBLE = rain:var( 'VISIBLE' )
local STEP    = rain:var( 'ROW_H' ) + rain:var( 'GAP' )
local SPARK_W = rain:var( 'SPARK_W' )
-- the line is drawn inside the meter, its lowest point is not cut
local SPARK_H = rain:var( 'SPARK_H' ) - 2
local WHITE   = '255,255,255'
-- the price line until its first quote, fading from the left
local STROKE  = '180 | 235,235,235,60 ; 0.0 | 235,235,235,255 ; 1.0'

-- wait before the tooltip of one row gives place to the one of another, so the
-- mouse can cross a row on its way into the tooltip
local SWITCH = 250

-- details of a row. Colors are written as in Rainmeter, the text is Markdown
local TIP = {
	font            = 'Segoe UI',
	fontSize        = 10,
	titleFontSize   = 11,
	textColor       = rain:var( 'COLOR_TEXT' ),
	backgroundColor = '20,20,20,245',
	borderColor     = '255,255,255,48',
	radius          = 8,
	margin          = 12,
	-- a long headline wraps
	maxWidth        = 380,
	fadeDuration    = 120,
	-- stays where it appeared while the mouse is on it, its links can be clicked
	interactive     = true,
	-- names for `[text]{name}`
	styles          = { up = UP, down = DOWN, muted = MUTED }
}

local rows    = {}
local loading = false
-- rows of the list above the visible area
local first   = 0
local status, promise, scan
-- tooltip of the details, the row under the mouse and the row it was written for
local popup, opened, shown
-- row under the mouse that waits to take the tooltip of another, and its timer
local waiting, switch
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


--- How long ago a news item was published, from its Unix time.
local function ago( published )
	local seconds = math.max( 0, os.time() - published )

	if seconds < 3600 then
		return 'há ' .. math.max( 1, math.floor( seconds / 60 )) .. ' min'
	end

	if seconds < 86400 then
		local hours = math.floor( seconds / 3600 )
		return 'há ' .. hours .. ( hours == 1 and ' hora' or ' horas' )
	end

	local days = math.floor( seconds / 86400 )
	return 'há ' .. days .. ( days == 1 and ' dia' or ' dias' )
end


--- The newest headlines of a response of the news.
-- @return (table|nil) List of `title`, `published` and `url`, or nil
-- @return (string) Message when there is no list
local function readNews( response )
	if not response.ok then
		return nil, 'HTTP ' .. response.status .. ' ' .. response.error
	end

	local data, err = response:json()

	if not data or type( data.items ) ~= 'table' then
		return nil, err or 'no items'
	end

	local list = {}

	for _, item in ipairs( data.items ) do
		if type( item.title ) == 'string' and type( item.published ) == 'number' then
			local path = item.storyPath

			list[ #list + 1 ] = {
				title     = item.title,
				published = item.published,
				url       = type( path ) == 'string' and STORIES .. path or nil
			}
		end
	end

	table.sort( list, function( a, b )
		return a.published > b.published
	end )

	while #list > NEWS_COUNT do
		table.remove( list )
	end

	return list
end


--- A percentage with its sign, in the color of its side.
local function percent( value )
	local sign, style = '', 'muted'

	if value > 0 then
		sign, style = '+', 'up'

	elseif value < 0 then
		sign, style = '-', 'down'
	end

	return '[' .. sign .. number( value, 2 ) .. '%]{' .. style .. '}'
end


--- Text of the details of an asset and of its news, what the source does not
-- answer is left out. Text that comes from the network goes through
-- `tooltip.escape`, so its marks are not read as Markdown.
local function details( asset, quote, news )
	local lines = {}

	local function add( text )
		lines[ #lines + 1 ] = text
	end

	local function money( value )
		return asset.currency .. number( value, asset.decimals )
	end

	-- rows of the table of numbers, a value alone goes in the last column
	local stats, ranges = {}, false

	local function stat( label, low, value )
		stats[ #stats + 1 ] = '| ' .. label .. ' | ' .. low .. ' | ' .. value .. ' |'
	end

	local function range( label, low, high )
		if type( low ) == 'number' and type( high ) == 'number' then
			stat( label, money( low ), money( high ))
			ranges = true
		end
	end

	if quote.traded then
		local exchange = type( quote.exchange ) == 'string' and quote.exchange .. ', ' or ''
		add( '[' .. tooltip.escape( exchange .. 'last trade ' .. quote.traded ) .. ']{muted}' )
		add( '' )
	end

	range( 'Day', quote.low, quote.high )
	range( '52 weeks', quote.yearLow, quote.yearHigh )

	-- indexes and currencies have no volume
	if type( quote.volume ) == 'number' and quote.volume > 0 then
		stat( 'Volume', '', number( quote.volume, 0 ))
	end

	stat( 'Previous close', '', money( quote.previous ))
	stat( 'Month', '', percent( math.round(( quote.price - quote.start ) / quote.start * 100, 2 )))

	-- the header only names the two ends of a range
	if ranges then
		add( '| | Mínima | Máxima |' )
	end

	add( '|:--|--:|--:|' )

	for _, line in ipairs( stats ) do
		add( line )
	end

	if news.list then
		add( '' )
		add( #news.list > 0 and '**Notícias**' or '*Sem notícias no TradingView*' )

		for _, item in ipairs( news.list ) do
			local title = tooltip.escape( item.title )

			if item.url then
				title = '[' .. title .. '](' .. item.url .. ')'
			end

			add( '- [' .. ago( item.published ) .. ']{muted} ' .. title )
		end

	elseif news.loading then
		add( '' )
		add( '*Carregando notícias...*' )
	end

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


--- Put the details of a row in the tooltip.
local function write( row )
	local quote = row.quote
	local text  = details( row.asset, quote, row.news )
	local name  = type( quote.name ) == 'string' and quote.name or row.asset.name
	local day   = math.round(( quote.price - quote.previous ) / quote.previous * 100, 2 )

	TIP.title = tooltip.escape( name ) .. '   ' .. percent( day )
	shown = row

	if popup then
		popup:update( text, TIP )
	else
		popup = tooltip( text, TIP )
	end
end


--- Ask for the news of a row, unless they are recent. The tooltip is written
-- again when they arrive, if the mouse is still on the row or on its tooltip.
local function fetchNews( row )
	local news = row.news

	if news.loading or ( news.at and os.time() - news.at < NEWS_AGE ) then
		return
	end

	news.loading = true

	local url = NEWS:format(( row.asset.market:gsub( ':', '%%3A' )))

	fetch.async( url, { timeout = 15000 }):send( function( _, response )
		local list, err = readNews( response )
		news.loading = false

		if list then
			news.list, news.at = list, os.time()
		else
			print.warn( '[Investing] news of ' .. row.asset.ticker .. ': ' .. err )
		end

		if opened == row or ( shown == row and popup:isHovered()) then
			write( row )
		end
	end )
end


--- Show the details of a row, once it has a quote.
local function show( row )
	local quote = row.quote

	if not quote then
		return
	end

	-- each row has a tooltip of its own, which appears next to the mouse
	if popup and shown ~= row then
		popup:destroy( TIP.fadeDuration )
		popup, shown = nil, nil
	end

	fetchNews( row )
	write( row )

	opened = row
	tint( quote.price < quote.previous )
end


--- The mouse entered a row. With the tooltip of another row on screen, this one
-- waits: the mouse may only be crossing it on its way into the tooltip.
local function enter( row )
	if popup and shown ~= row and popup:isVisible() then
		waiting = row
		switch:restart()
	else
		show( row )
	end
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
		print.warn( '[Investing] market status: ' .. ( err or 'no data' ))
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
			print.warn( '[Investing] ' .. row.asset.symbol .. ': ' .. err )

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

	switch:cancel()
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
		enter( rows[ index ])
	end )
	card:event( 'leave', function()
		switch:cancel()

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
		news    = {},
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
	switch = timer.after( SWITCH, function()
		show( waiting )
	end )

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
