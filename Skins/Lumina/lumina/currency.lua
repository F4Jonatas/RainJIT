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
-- @module lumina.currency

local meter = require( 'meter' )
local S     = require( 'lumina.state' )
local http  = require( 'lumina.http' )
local Get, LogFetchError, Table, Text, UA_APP, UA_BROWSER = http.Get, http.LogFetchError, http.Table, http.Text, http.UA_APP, http.UA_BROWSER

local CURR_FALLBACK = 'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json'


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


local function FormatRate( val )
	if not val then
		return '--'
	end

	local a = math.abs( val )
	if a >= 100 then
		return string.format( '%.2f', val )
	elseif a >= 10 then
		return string.format( '%.3f', val )
	else
		return string.format( '%.4f', val )
	end
end


local function FormatDelta( val, rate )
	if not val then
		return '--'
	end

	local a = math.abs( rate or 1 )
	local sign = ( val > 0 ) and '+' or ''

	if a >= 100 then
		return string.format( '%s%.2f', sign, val )
	elseif a >= 10 then
		return string.format( '%s%.3f', sign, val )
	else
		return string.format( '%s%.4f', sign, val )
	end
end


--- Resolves the currency codes of a pair slot.
-- @param (number) idx - 1..3
-- @return (string, string) base code, quote code
local function GetPairCodes( idx )
	local p = S.pairRaw[ idx ]
	local rawBase  = p and p[ 1 ] or rain:var( 'Pair' .. idx .. 'Base' )
	local rawQuote = p and p[ 2 ] or rain:var( 'Pair' .. idx .. 'Quote' )

	return ResolveCurrency( rawBase ) or 'USD', ResolveCurrency( rawQuote ) or 'MYR'
end


local function RenderCurrencyRow( idx, baseCode, quoteCode, curRate, prevRate )
	local upColor   = '74,222,128,255'
	local downColor = '248,113,113,255'
	local flatColor = '185,194,210,220'

	local s = S.scale or 1.0
	local scaleMod  = string.format( ' | Scale %.3f,%.3f,0,0', s, s )
	local upShape   = 'Path Arrow | Fill Color 74,222,128,255 | StrokeWidth 0' .. scaleMod
	local upPath    = '8,2 | LineTo 14,9 | LineTo 10.5,9 | LineTo 10.5,14 | LineTo 5.5,14 | LineTo 5.5,9 | LineTo 2,9 | ClosePath 1'
	local downShape = 'Path Arrow | Fill Color 248,113,113,255 | StrokeWidth 0' .. scaleMod
	local downPath  = '8,14 | LineTo 14,7 | LineTo 10.5,7 | LineTo 10.5,2 | LineTo 5.5,2 | LineTo 5.5,7 | LineTo 2,7 | ClosePath 1'
	local flatShape = string.format( 'Rectangle %.2f,%.2f,%.2f,%.2f,%.2f | Fill Color 185,194,210,200 | StrokeWidth 0', 3 * s, 7 * s, 10 * s, 2 * s, 1 * s )

	rain:bang( 'setOption', 'MeterPair' .. idx, 'Text', baseCode .. ' / ' .. quoteCode )

	if not curRate then
		rain:bang( 'setOption', 'MeterRate' .. idx, 'Text', 'N/A' )
		rain:bang( 'setOption', 'MeterArrow' .. idx, 'Shape', flatShape )
		rain:bang( 'setOption', 'MeterDelta' .. idx, 'Text', '--' )
		rain:bang( 'setOption', 'MeterDelta' .. idx, 'FontColor', flatColor )
		rain:bang( 'setOption', 'MeterPct' .. idx, 'Text', '(--)' )
		rain:bang( 'setOption', 'MeterPct' .. idx, 'FontColor', flatColor )
		return
	end

	rain:bang( 'setOption', 'MeterRate' .. idx, 'Text', FormatRate( curRate ))

	if prevRate and prevRate > 0 then
		local delta = curRate - prevRate
		local pct   = ( delta / prevRate ) * 100.0
		local col   = flatColor

		if delta > 0.000001 then
			col = upColor
			rain:bang( 'setOption', 'MeterArrow' .. idx, 'Shape', upShape )
			rain:bang( 'setOption', 'MeterArrow' .. idx, 'Arrow', upPath )

		elseif delta < -0.000001 then
			col = downColor
			rain:bang( 'setOption', 'MeterArrow' .. idx, 'Shape', downShape )
			rain:bang( 'setOption', 'MeterArrow' .. idx, 'Arrow', downPath )

		else
			rain:bang( 'setOption', 'MeterArrow' .. idx, 'Shape', flatShape )
		end

		local pctSign = ( pct > 0 ) and '+' or ''
		rain:bang( 'setOption', 'MeterDelta' .. idx, 'Text', FormatDelta( delta, curRate ))
		rain:bang( 'setOption', 'MeterDelta' .. idx, 'FontColor', col )
		rain:bang( 'setOption', 'MeterPct' .. idx, 'Text', string.format( '(%s%.2f%%)', pctSign, pct ))
		rain:bang( 'setOption', 'MeterPct' .. idx, 'FontColor', col )

	else
		rain:bang( 'setOption', 'MeterArrow' .. idx, 'Shape', flatShape )
		rain:bang( 'setOption', 'MeterDelta' .. idx, 'Text', '--' )
		rain:bang( 'setOption', 'MeterDelta' .. idx, 'FontColor', flatColor )
		rain:bang( 'setOption', 'MeterPct' .. idx, 'Text', '(0.00%)' )
		rain:bang( 'setOption', 'MeterPct' .. idx, 'FontColor', flatColor )
	end
end


--- Renders one pair from the fallback cross rates (or N/A when unknown).
-- @param (number) idx
local function RenderFromFallback( idx )
	local baseCode, quoteCode = GetPairCodes( idx )
	local rates = Table( S.currFallbackRates )
	local b = tonumber( rates[ baseCode:lower() ])
	local q = tonumber( rates[ quoteCode:lower() ])

	if b and q and b > 0 then
		RenderCurrencyRow( idx, baseCode, quoteCode, q / b, nil )
	else
		RenderCurrencyRow( idx, baseCode, quoteCode, nil, nil )
	end
end


--- Handles the fallback currency document.
-- @param (table) data - Decoded JSON, `data.usd` holds the rates
local function OnCurrFallbackLoaded( data )
	S.currFallbackRates = data.usd

	for i = 1, 3 do
		if S.currNeedsFallback[ i ] then
			RenderFromFallback( i )
		end
	end

	rain:bang( 'setOption', 'MeterCurrUpdated', 'Text', 'Updated ' .. ( Text( data.date ) or os.date( '%H:%M' )))
	rain:bang( 'updateMeterGroup', 'Currency' )
	rain:bang( 'redraw' )
end


--- The fallback source failed too: show N/A on the pairs that needed it.
local function OnCurrFallbackFailed()
	for i = 1, 3 do
		if S.currNeedsFallback[ i ] then
			RenderFromFallback( i )
		end
	end

	rain:bang( 'setOption', 'MeterCurrUpdated', 'Text', 'Offline' )
	rain:bang( 'updateMeterGroup', 'Currency' )
	rain:bang( 'redraw' )
end


--- Fetches the fallback rates once for all pairs that need them.
local function RequestCurrFallback()
	if S.currFallbackPending then
		return
	end

	S.currFallbackPending = true

	Get( CURR_FALLBACK, UA_APP, function( response )
		S.currFallbackPending = false

		local data = Table( response.ok and response:json() )
		if type( data.usd ) == 'table' then
			OnCurrFallbackLoaded( data )
			return
		end

		LogFetchError( 'currency-fallback', response )
		OnCurrFallbackFailed()
	end)
end


--- Primary source failed for a pair: use cached fallback rates or fetch them.
-- @param (number) idx
local function OnCurrPairError( idx )
	idx = tonumber( idx )
	S.currNeedsFallback[ idx ] = true

	if S.currFallbackRates then
		RenderFromFallback( idx )
		rain:bang( 'updateMeterGroup', 'Currency' )
		rain:bang( 'redraw' )

	else
		RequestCurrFallback()
	end
end


--- Renders a Yahoo Finance chart document for a pair.
-- @param (number) idx
-- @param (table) data - Decoded JSON
local function OnCurrPairLoaded( idx, data )
	local result = Table( Table( Table( data.chart ).result )[ 1 ])
	local meta   = Table( result.meta )
	local price  = tonumber( meta.regularMarketPrice )
	local prev   = tonumber( meta.chartPreviousClose ) or tonumber( meta.previousClose )

	if not price then
		OnCurrPairError( idx )
		return
	end

	local baseCode, quoteCode = GetPairCodes( idx )
	RenderCurrencyRow( idx, baseCode, quoteCode, price, prev )

	rain:bang( 'setOption', 'MeterCurrUpdated', 'Text', 'Live ' .. os.date( '%H:%M' ))
	rain:bang( 'updateMeterGroup', 'Currency' )
	rain:bang( 'redraw' )
end


--- Fetches one currency pair.
-- @param (number) idx - 1..3
local function FetchCurrencyPair( idx )
	idx = tonumber( idx )
	if not idx or idx < 1 or idx > 3 then
		return
	end

	S.currNeedsFallback[ idx ] = false
	S.currToken[ idx ] = ( S.currToken[ idx ] or 0 ) + 1
	local token = S.currToken[ idx ]

	local baseCode, quoteCode = GetPairCodes( idx )
	rain:bang( 'setOption', 'MeterPair' .. idx, 'Text', baseCode .. ' / ' .. quoteCode )

	if baseCode == quoteCode then
		RenderCurrencyRow( idx, baseCode, quoteCode, 1.0, 1.0 )
		rain:bang( 'updateMeterGroup', 'Currency' )
		rain:bang( 'redraw' )
		return
	end

	local url = 'https://query1.finance.yahoo.com/v8/finance/chart/' .. baseCode .. quoteCode .. '=X?range=1d&interval=1d'

	Get( url, UA_BROWSER, function( response )
		if token ~= S.currToken[ idx ] then
			return
		end

		local data = response.ok and response:json()
		if type( data ) == 'table' then
			OnCurrPairLoaded( idx, data )
			return
		end

		LogFetchError( 'currency-' .. idx, response )
		OnCurrPairError( idx )
	end)
end


--- Reloads the three pairs.
local function FetchCurrency()
	S.currFallbackRates = nil -- never reuse stale cross rates across refreshes

	meter( 'MeterCurrUpdated' ):text( 'Updating...' ):update()
	rain:bang( 'redraw' )

	for i = 1, 3 do
		FetchCurrencyPair( i )
	end
end


--- InputText handler: sets a pair from text such as "USD / MYR", "usa to japan".
-- @param (number) idx - 1..3
local function OnPairInput( idx )
	idx = tonumber( idx )
	local s = tostring( rain:var( 'InputBuffer' ) or '' )
	if not idx or idx < 1 or idx > 3 or s == '' then
		return
	end

	-- Split by '/', ' to ', '-', ',' or whitespace (multi-word countries are supported)
	local left, right = s:match( '^(.+)%s*/%s*(.+)$' )
	if not left then left, right = s:match( '^(.+)%s+to%s+(.+)$' ) end
	if not left then left, right = s:match( '^(.+)%s*%-%s*(.+)$' ) end
	if not left then left, right = s:match( '^(.+)%s*,%s*(.+)$' ) end
	if not left then left, right = s:match( '^(%S+)%s+(%S+)$' ) end

	if not left or not right then
		return
	end

	local baseCode  = ResolveCurrency( left )
	local quoteCode = ResolveCurrency( right )
	if not baseCode or not quoteCode then
		return
	end

	S.pairRaw[ idx ] = { baseCode, quoteCode }

	-- In memory (shown by the input box) and on disk
	rain:var( 'Pair' .. idx .. 'Base', baseCode )
	rain:var( 'Pair' .. idx .. 'Base', baseCode, S.settingsFile )
	rain:var( 'Pair' .. idx .. 'Quote', quoteCode )
	rain:var( 'Pair' .. idx .. 'Quote', quoteCode, S.settingsFile )

	FetchCurrencyPair( idx )
end

return {
	FetchCurrency = FetchCurrency,
	FetchCurrencyPair = FetchCurrencyPair,
	OnPairInput = OnPairInput
}
