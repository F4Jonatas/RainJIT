--- Source of quotes: CNBC. The price comes from one endpoint and the history
-- from another, which gives a year of days and lags behind the price.
--
-- The functions are the ones described in `sources.yahoo`. Symbols are written
-- as on CNBC: `BT.A-GB`, `ERIC`, `.BVSP`, `BRL=`.
--
-- @module sources.cnbc
-- @author F4Jonatas
-- @license GPL v2.0 License

local QUOTE   = 'https://quote.cnbc.com/quote-html-webservice/restQuote/symbolType/symbol?symbols=%s&requestMethod=itv&noform=1&output=json'
local HISTORY = 'https://ts-api.cnbc.com/harmony/app/charts/1M.json?symbol=%s'
local PAGE    = 'https://www.cnbc.com/quotes/%s'

local source = {}


--- Escape a symbol for a URL.
local function escape( symbol )
	return ( symbol:gsub( '[^%w%.%-]', function( char )
		return ( '%%%02X' ):format( char:byte() )
	end ))
end


--- Numbers of the quote are text with thousand separators: `166,996.88`.
local function number( text )
	return type( text ) == 'string' and tonumber(( text:gsub( ',', '' ))) or nil
end


--- Decode a response, nil and the reason when it has no JSON.
local function decode( response )
	if not response.ok then
		return nil, 'HTTP ' .. response.status .. ' ' .. response.error
	end

	return response:json()
end


--- Closes of the last month and the close before it, as `range=1mo` of Yahoo.
-- The price of the day is appended when the history does not have it yet.
local function month( bars, price, day )
	local limit = os.date( '*t' )
	limit.month = limit.month - 1

	local from = os.date( '%Y%m%d', os.time( limit ))
	local closes, start, last = {}, nil, nil

	for _, bar in ipairs( bars ) do
		local date  = bar.tradeTime:sub( 1, 8 )
		local close = tonumber( bar.close )

		if close and date < from then
			start = close

		elseif close then
			closes[ #closes + 1 ] = close
			last = date
		end
	end

	if last and last >= day then
		closes[ #closes ] = price
	else
		closes[ #closes + 1 ] = price
	end

	return closes, start or closes[1]
end


function source.urls( symbol )
	return { QUOTE:format( escape( symbol )), HISTORY:format( escape( symbol )) }
end


function source.page( symbol )
	return PAGE:format( escape( symbol ))
end


function source.read( response, past )
	local data, err = decode( response )
	local result = data and data.FormattedQuoteResult
	local item   = result and result.FormattedQuote and result.FormattedQuote[1]

	if not item then
		return nil, err or 'no result'
	end

	local price, previous = number( item.last ), number( item.previous_day_closing )

	if not price or not previous or previous == 0 then
		return nil, 'no price'
	end

	local history, failure = decode( past )
	local bars = history and history.barData and history.barData.priceBars

	if not bars then
		return nil, failure or 'no history'
	end

	-- `2026-12-28T18:00:02.038-03:00` to `20261228`
	local day = type( item.last_time ) == 'string' and item.last_time:sub( 1, 10 ):gsub( '-', '' ) or os.date( '%Y%m%d' )
	local closes, start = month( bars, price, day )

	local mm, dd, hour = tostring( item.last_time ):match( '^%d+-(%d+)-(%d+)T(%d+:%d+)' )

	return {
		price    = price,
		previous = previous,
		start    = start,
		closes   = closes,
		name     = item.name,
		exchange = item.exchange,
		traded   = hour and dd .. '/' .. mm .. ' ' .. hour,
		low      = number( item.low ),
		high     = number( item.high ),
		yearLow  = number( item.yrloprice ),
		yearHigh = number( item.yrhiprice ),
		volume   = number( item.volume )
	}
end


return source
