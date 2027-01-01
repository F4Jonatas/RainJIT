--- Live forex pairs: Yahoo Finance with a fawazahmed0 fallback.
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
-- @module currency

local meter = require( 'meter' )
local http  = require( 'http'  )
local ui    = require( 'ui'    )
local tips  = require( 'tips'  )
local Get, LogFetchError, Table, Text, UA_APP, UA_BROWSER = http.Get, http.LogFetchError, http.Table, http.Text, http.UA_APP, http.UA_BROWSER

local CURR_FALLBACK = 'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json'

local ROW_REST, ROW_HOVER = '255,255,255,1', '255,255,255,18'

-- cross rates of the fallback source, dropped on every refresh
local fallbackRates
local fallbackPending = false
local needsFallback   = {}
-- invalidates late answers of an older request of each pair
local tokens = {}

local rows = {}
local status


-- Currency code and every country or alias (lower case) that resolves to it
local CURRENCY_ALIASES = {
	-- Southeast & East Asia
	MYR = { 'malaysia', 'malaysian', 'ringgit', 'my' },
	SGD = { 'singapore', 'singaporean', 'sg' },
	CNY = { 'china', 'chinese', 'yuan', 'rmb', 'cn' },
	TWD = { 'taiwan', 'taiwanese', 'ntd', 'tw' },
	JPY = { 'japan', 'japanese', 'yen', 'jp' },
	KRW = { 'korea', 'south korea', 'korean', 'won', 'kr' },
	HKD = { 'hong kong', 'hongkong', 'hk' },
	MOP = { 'macau', 'macao' },
	THB = { 'thailand', 'thai', 'baht', 'th' },
	IDR = { 'indonesia', 'indonesian', 'rupiah', 'id' },
	VND = { 'vietnam', 'vietnamese', 'dong', 'vn' },
	PHP = { 'philippines', 'philippine', 'peso', 'ph' },
	BND = { 'brunei', 'bn' },
	KHR = { 'cambodia' },
	MMK = { 'myanmar' },
	LAK = { 'laos' },

	-- South Asia & Middle East
	INR = { 'india', 'indian', 'rupee', 'in' },
	PKR = { 'pakistan' },
	BDT = { 'bangladesh' },
	LKR = { 'sri lanka' },
	NPR = { 'nepal' },
	AED = { 'uae', 'dubai', 'emirates' },
	SAR = { 'saudi', 'saudi arabia' },
	QAR = { 'qatar' },
	KWD = { 'kuwait' },
	BHD = { 'bahrain' },
	OMR = { 'oman' },
	ILS = { 'israel' },
	TRY = { 'turkey', 'turkiye' },

	-- Americas
	USD = { 'us', 'usa', 'u.s.', 'u.s.a.', 'united states', 'america', 'american', 'dollar' },
	CAD = { 'canada', 'canadian', 'ca' },
	MXN = { 'mexico', 'mexican' },
	BRL = { 'brazil', 'brazilian' },
	ARS = { 'argentina' },
	CLP = { 'chile' },
	COP = { 'colombia' },
	PEN = { 'peru' },

	-- Europe
	GBP = { 'uk', 'u.k.', 'united kingdom', 'britain', 'england', 'british', 'pound', 'sterling', 'gb' },
	EUR = {
		'europe', 'euro', 'eu', 'eurozone',
		'germany', 'france', 'italy', 'spain', 'netherlands', 'belgium',
		'austria', 'ireland', 'portugal', 'finland', 'greece'
	},
	CHF = { 'switzerland', 'swiss', 'ch' },
	SEK = { 'sweden' },
	NOK = { 'norway' },
	DKK = { 'denmark' },
	PLN = { 'poland' },
	CZK = { 'czech', 'czechia' },
	HUF = { 'hungary' },
	RON = { 'romania' },
	RUB = { 'russia' },
	UAH = { 'ukraine' },

	-- Oceania & Africa
	AUD = { 'australia', 'australian', 'aussie', 'au' },
	NZD = { 'new zealand', 'nz' },
	ZAR = { 'south africa' },
	EGP = { 'egypt' },
	NGN = { 'nigeria' },
	KES = { 'kenya' },
	MAD = { 'morocco' }
}

-- Words shared by several currencies: they only decide when no country is named
local GENERIC_ALIASES = { dollar = true, pound = true, rupee = true, peso = true }

-- alias -> currency code, built once from the table above
local COUNTRY_TO_CURRENCY = {}

for code, aliases in pairs( CURRENCY_ALIASES ) do
	for _, alias in ipairs( aliases ) do
		COUNTRY_TO_CURRENCY[ alias ] = code
	end
end


--- Maps a country, alias or ISO code to a currency code.
-- @param (string) input
-- @return (string|nil)
local function ResolveCurrency( input )
	local s = string.trim( tostring( input or '' )):lower()
	if s == '' then
		return nil
	end

	-- Check country/alias map first
	if COUNTRY_TO_CURRENCY[ s ] then
		return COUNTRY_TO_CURRENCY[ s ]
	end

	-- 3-letter ISO code (e.g. sgd, myr, twd, cny, usd, jpy)
	if s:match( '^[a-z][a-z][a-z]$' ) then
		return s:upper()
	end

	-- Country inside a longer text (e.g. "united states of america"). The longest
	-- alias wins, so "romanian" is not taken as "oman".
	local found, size = nil, 3

	for alias, code in pairs( COUNTRY_TO_CURRENCY ) do
		if #alias > size and not GENERIC_ALIASES[ alias ] and s:find( alias, 1, true ) then
			found, size = code, #alias
		end
	end

	if found then
		return found
	end

	-- Short aliases only count as whole words (e.g. "sg dollar")
	for word in s:gmatch( '%S+' ) do
		if #word < 4 and COUNTRY_TO_CURRENCY[ word ] then
			return COUNTRY_TO_CURRENCY[ word ]
		end
	end

	-- No country named: "some dollar" is still a dollar
	for word in pairs( GENERIC_ALIASES ) do
		if s:find( word, 1, true ) then
			return COUNTRY_TO_CURRENCY[ word ]
		end
	end

	return nil
end


-- Decimals that suit the size of a rate
local function Decimals( value )
	local a = math.abs( value )

	if a >= 100 then
		return 2
	elseif a >= 10 then
		return 3
	end

	return 4
end


local function Number( value, decimals )
	return string.format( '%.' .. decimals .. 'f', value )
end


local function Status( text )
	status:text( text )
	ui.commit( 'currency' )
end


--- Draws one row and keeps its values for the tooltip.
-- @param (number) idx - 1..3
-- @param (number|nil) rate - nil when no source has the pair
-- @param (number|nil) previous - Previous close, nil when unknown
-- @param (string|nil) source - Where the rate comes from
local function RenderRow( idx, rate, previous, source )
	local row = rows[ idx ]
	row.rate, row.previous, row.source = rate, previous, source

	row.value:text( rate and Number( rate, Decimals( rate )) or 'N/A' )

	local text, color = '--', ui.muted

	if rate and previous and previous > 0 then
		local pct = ( rate - previous ) / previous * 100
		text = string.format( '%.2f%%', pct )

		if rate - previous > 0.000001 then
			text, color = '+' .. text, ui.up

		elseif rate - previous < -0.000001 then
			color = ui.down
		end
	end

	row.change:text( text ):fontcolor( color )
	row.pill:fill( color .. ',40' )
end


local function RenderPair( idx )
	rows[ idx ].label:text( rows[ idx ].base .. ' / ' .. rows[ idx ].quote )
end


--- Renders one pair from the fallback cross rates (or N/A when unknown).
-- @param (number) idx
local function RenderFromFallback( idx )
	local rates = Table( fallbackRates )
	local b = tonumber( rates[ rows[ idx ].base:lower() ])
	local q = tonumber( rates[ rows[ idx ].quote:lower() ])

	if b and q and b > 0 then
		RenderRow( idx, q / b, nil, 'fawazahmed0, daily' )
	else
		RenderRow( idx, nil, nil, nil )
	end
end


--- Fetches the fallback rates once for all pairs that need them.
local function RequestFallback()
	if fallbackPending then
		return
	end

	fallbackPending = true

	Get( CURR_FALLBACK, UA_APP, function( response )
		fallbackPending = false

		local data = Table( response.ok and response:json() )
		local ok = type( data.usd ) == 'table'

		if ok then
			fallbackRates = data.usd
		else
			LogFetchError( 'currency-fallback', response )
		end

		for i = 1, 3 do
			if needsFallback[ i ] then
				-- without any rate the values already on screen stay there
				if ok or not rows[ i ].rate then
					RenderFromFallback( i )
				end
			end
		end

		-- a live pair keeps its own status
		for i = 1, 3 do
			if not needsFallback[ i ] then
				ui.commit( 'currency' )
				return
			end
		end

		Status( ok and ( 'Daily ' .. ( Text( data.date ) or os.date( '%H:%M' ))) or 'Offline' )
	end )
end


--- Primary source failed for a pair: use cached fallback rates or fetch them.
-- @param (number) idx
local function OnPairError( idx )
	needsFallback[ idx ] = true

	if fallbackRates then
		RenderFromFallback( idx )
		ui.commit( 'currency' )

	else
		RequestFallback()
	end
end


--- Fetches one currency pair.
-- @param (number) idx - 1..3
local function FetchPair( idx )
	local row = rows[ idx ]

	needsFallback[ idx ] = false
	tokens[ idx ] = ( tokens[ idx ] or 0 ) + 1
	local token = tokens[ idx ]

	RenderPair( idx )

	if row.base == row.quote then
		RenderRow( idx, 1.0, 1.0, 'same currency' )
		ui.commit( 'currency' )
		return
	end

	local url = 'https://query1.finance.yahoo.com/v8/finance/chart/' .. row.base .. row.quote .. '=X?range=1d&interval=1d'

	Get( url, UA_BROWSER, function( response )
		if token ~= tokens[ idx ] then
			return
		end

		local data = Table( response.ok and response:json() )
		local meta = Table( Table( Table( Table( data.chart ).result )[ 1 ]).meta )
		local price = tonumber( meta.regularMarketPrice )

		if price then
			RenderRow( idx, price, tonumber( meta.chartPreviousClose ) or tonumber( meta.previousClose ), 'Yahoo Finance' )
			Status( 'Live ' .. os.date( '%H:%M' ))
			return
		end

		LogFetchError( 'currency-' .. idx, response )
		OnPairError( idx )
	end )
end


--- Reloads the three pairs. Values on screen stay until the answers arrive.
local function Fetch()
	fallbackRates = nil -- never reuse stale cross rates across refreshes

	for i = 1, 3 do
		FetchPair( i )
	end
end


--- InputText handler: sets a pair from text such as "USD / MYR", "usa to japan".
-- @param (number) idx - 1..3
local function OnPairInput( idx )
	idx = tonumber( idx )
	local s = string.trim( tostring( rain:var( 'InputBuffer' ) or '' ))
	if not rows[ idx ] or s == '' then
		return
	end

	-- Split by '/', ' to ', '-', ',' or whitespace (multi-word countries are supported)
	local left, right = s:match( '^(.+)%s*/%s*(.+)$' )
	if not left then left, right = s:match( '^(.+)%s+to%s+(.+)$' ) end
	if not left then left, right = s:match( '^(.+)%s*%-%s*(.+)$' ) end
	if not left then left, right = s:match( '^(.+)%s*,%s*(.+)$' ) end
	if not left then left, right = s:match( '^(%S+)%s+(%S+)$' ) end

	local base  = left and ResolveCurrency( left )
	local quote = right and ResolveCurrency( right )

	if not base or not quote then
		Status( 'Unknown pair: ' .. s )
		return
	end

	local row = rows[ idx ]
	row.base, row.quote = base, quote
	row.rate, row.previous = nil, nil
	row.value:text( '...' )

	ui.save( 'Pair' .. idx .. 'Base', base )
	ui.save( 'Pair' .. idx .. 'Quote', quote )

	FetchPair( idx )
	ui.commit( 'currency' )
end


local function PairTip( idx )
	local row = rows[ idx ]
	local rate, previous = row.rate, row.previous
	local decimals = rate and Decimals( rate )
	local change

	if rate and previous then
		local style = rate > previous and 'up' or rate < previous and 'down' or 'muted'
		change = string.format( '[%+.' .. decimals .. 'f]{%s}', rate - previous, style )
	end

	local text = tips.table({
		{ 'Rate'          , rate and Number( rate, decimals ) or 'N/A' },
		{ 'Previous close', previous and Number( previous, decimals ) },
		{ 'Change'        , change },
		{ '1 ' .. row.quote, rate and rate > 0 and Number( 1 / rate, Decimals( 1 / rate )) .. ' ' .. row.base },
		{ 'Source'        , row.source }
	})

	return text .. '\n\n[Click to change the pair]{muted}', { title = row.base .. ' / ' .. row.quote }
end


--- Get the meters and give them their mouse actions. Call it from `rain:init()`.
local function Init()
	status = meter( 'currencyStatus' )

	for i = 1, 3 do
		rows[ i ] = {
			base   = ResolveCurrency( rain:var( 'Pair' .. i .. 'Base'  )) or 'USD',
			quote  = ResolveCurrency( rain:var( 'Pair' .. i .. 'Quote' )) or 'MYR',
			label  = meter( 'pair'   .. i ),
			value  = meter( 'rate'   .. i ),
			change = meter( 'change' .. i ),
			pill   = meter( 'pill'   .. i )
		}

		local hit = meter( 'pairHit' .. i )

		local function paint( color )
			hit:fill( color )
			ui.touch( hit )
		end

		tips.bind( hit,
			function() return PairTip( i ) end,
			function() paint( ROW_HOVER ) end,
			function() paint( ROW_REST ) end
		)

		hit:event( 'leftup', function()
			ui.ask( 'measureInputPair' .. i )
		end )

		hit:update()
		RenderPair( i )
	end

	ui.commit( 'currency' )
end


return {
	init        = Init,
	fetch       = Fetch,
	onPairInput = OnPairInput
}
