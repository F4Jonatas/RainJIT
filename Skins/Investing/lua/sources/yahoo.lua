--- Source of quotes: Yahoo Finance. The chart endpoint gives the price and the
-- daily closes of the last month in one request.
--
-- Every source has the same three functions:
--
--   `urls( symbol )` - List of the addresses to request.
--   `read( ... )`    - Their responses, in the same order, to a quote: a table
--                      with `price`, `previous` close, `start` of the period and
--                      `closes`. Or nil and an error message. For the details of
--                      the asset it also has, when the site answers them: `name`,
--                      `exchange`, `traded` (day and time of the last trade),
--                      `low`, `high`, `yearLow`, `yearHigh` and `volume`.
--   `page( symbol )` - Address of the page of the asset.
--
-- @module sources.yahoo
-- @author F4Jonatas
-- @license GPL v2.0 License

local CHART = 'https://query1.finance.yahoo.com/v8/finance/chart/%s?range=1mo&interval=1d'
local PAGE  = 'https://finance.yahoo.com/quote/%s/'

local source = {}


--- Escape a symbol for a URL.
local function escape( symbol )
	return ( symbol:gsub( '%^', '%%5E' ))
end


--- Close of the day before the last trade. The chart endpoint does not give it
-- for a range of a month, it is taken from the daily closes.
local function yesterday( result, closes )
	local offset = result.meta.gmtoffset
	local today  = math.floor(( result.meta.regularMarketTime + offset ) / 86400 )
	local times  = result.timestamp or {}

	for index = #times, 1, -1 do
		local day = math.floor(( times[ index ] + offset ) / 86400 )

		if day < today and type( closes[ index ]) == 'number' then
			return closes[ index ]
		end
	end
end


function source.urls( symbol )
	return { CHART:format( escape( symbol )) }
end


function source.page( symbol )
	return PAGE:format( escape( symbol ))
end


function source.read( response )
	if not response.ok then
		return nil, 'HTTP ' .. response.status .. ' ' .. response.error
	end

	local data, err = response:json()
	local result = data and type( data.chart ) == 'table' and type( data.chart.result ) == 'table' and data.chart.result[1]

	if not result then
		return nil, err or 'no result'
	end

	-- `chartPreviousClose` is the close before the whole range
	local price, start = result.meta.regularMarketPrice, result.meta.chartPreviousClose
	local quote  = result.indicators and result.indicators.quote and result.indicators.quote[1]
	local closes = quote and quote.close or {}
	-- an asset without an earlier day in the range was listed today
	local previous = yesterday( result, closes ) or start

	if type( price ) ~= 'number' or type( start ) ~= 'number' or previous == 0 then
		return nil, 'no price'
	end

	-- the day of the last trade may still be without its close
	if #closes > 0 and type( closes[ #closes ]) ~= 'number' then
		closes[ #closes ] = price
	end

	local meta = result.meta

	return {
		price    = price,
		previous = previous,
		start    = start,
		closes   = closes,
		name     = meta.longName or meta.shortName,
		exchange = meta.fullExchangeName,
		traded   = os.date( '%d/%m %H:%M', meta.regularMarketTime ),
		low      = meta.regularMarketDayLow,
		high     = meta.regularMarketDayHigh,
		yearLow  = meta.fiftyTwoWeekLow,
		yearHigh = meta.fiftyTwoWeekHigh,
		volume   = meta.regularMarketVolume
	}
end


return source
