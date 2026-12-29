--- RSS / Atom reader, feed buttons and auto-rotation.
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
-- @module lumina.feeds

local html = require( 'html' )
local S    = require( 'lumina.state' )
local http = require( 'lumina.http' )
local Get, LogFetchError, UA_BROWSER = http.Get, http.LogFetchError, http.UA_BROWSER


--- Plain, single line text of a feed value.
-- The XML parser already handled CDATA and XML entities, but titles may still
-- carry HTML tags or entities (`&nbsp;`, `&rsquo;`), decoded by the HTML parser.
-- @param (string) value
-- @return (string)
local function PlainText( value )
	if value:find( '[<&]' ) then
		value = html.parse( value ):root():text()
	end

	return string.trim(( value:gsub( '%s+', ' ' )))
end


--- Text of the first node found by `xpath`, or an empty string.
-- @param (userdata) node - xml.node used as context
-- @param (string) xpath
-- @return (string)
local function TextOf( node, xpath )
	local found = node:select_single( xpath )
	if not found then
		return ''
	end

	-- Atom `type="xhtml"` keeps the text inside child elements
	return PlainText( found:select_single( '*' ) and found:inner_xml() or found:text() )
end


--- Address of a channel, item or entry: RSS keeps it as text, Atom in `href`.
-- @param (userdata) node - xml.node used as context
-- @return (string)
local function LinkOf( node )
	local link = node:select_single( 'link[@rel="alternate"]' ) or node:select_single( 'link[not(@rel)]' )
	if not link then
		return ''
	end

	local href = link:attribute( 'href' )
	if href == '' then
		href = link:text()
	end

	return string.trim( href )
end


--- Reads an RSS 2.0, RSS 1.0 (RDF) or Atom document.
-- @param (userdata|nil) doc - xml.document
-- @return (string, string, table) feed title, feed site, up to 10 `{ title, link }`
local function ParseFeed( doc )
	local root = doc and doc:root()
	if not root then
		return '', '', {}
	end

	-- RSS and RDF describe the feed inside <channel>, Atom on the root itself
	local channel = root:select_single( 'channel' ) or root
	local entries = doc:select( '//item | //entry' )
	local items   = {}

	for i = 1, entries:size() do
		local entry = entries:get( i )
		local title = TextOf( entry, 'title' )

		if title ~= '' then
			local link = LinkOf( entry )
			if link == '' then
				link = TextOf( entry, 'guid' )
			end

			items[ #items + 1 ] = { title = title, link = link }
			if #items >= 10 then break end
		end
	end

	return TextOf( channel, 'title' ), LinkOf( channel ), items
end


--- Renders a feed.
-- @param (userdata|nil) doc - xml.document, nil when the body is not valid XML
local function OnRSSLoaded( doc )
	S.rssLoading      = false
	S.rssLoadingTicks = 0

	local parsedTitle, parsedLink, items = ParseFeed( doc )
	S.feedSiteUrl = parsedLink

	local configuredName = rain:var( 'Feed' .. S.activeFeed .. 'Name' )
	local displayTitle   = configuredName or ( parsedTitle ~= '' and parsedTitle ) or ( 'Feed ' .. S.activeFeed )

	rain:bang( 'setOption', 'MeterFeedTitle', 'Text', displayTitle )
	rain:bang( 'setOption', 'MeterFeedStatus', 'Text', ( '%d/7 #SymBullet# %s' ):format( S.activeFeed, os.date( '%H:%M' )))

	if #items == 0 then
		for i = 1, 10 do
			S.articleUrls[ i ] = nil
			rain:bang( 'setOption', 'MeterNews' .. i, 'ToolTipText', '' )
			rain:bang( 'setOption', 'MeterNews' .. i, 'Text', ( i == 1 ) and 'Unable to parse feed items - click refresh to retry.' or '' )
		end

	else
		for i = 1, 10 do
			local it    = items[ i ]
			local title = it and it.title or ''

			S.articleUrls[ i ] = it and it.link
			rain:bang( 'setOption', 'MeterNews' .. i, 'Text', title )
			rain:bang( 'setOption', 'MeterNews' .. i, 'ToolTipText', title )
		end
	end

	rain:bang( 'updateMeterGroup', 'RSS' )
	rain:bang( 'redraw' )
end


--- Shows the "feed unavailable" state.
local function OnRSSError()
	S.rssLoading      = false
	S.rssLoadingTicks = 0
	S.feedSiteUrl     = ''

	rain:bang( 'setOption', 'MeterFeedStatus', 'Text', 'Failed' )

	for i = 1, 10 do
		S.articleUrls[ i ] = nil
		rain:bang( 'setOption', 'MeterNews' .. i, 'Text', ( i == 1 ) and 'Feed unavailable - check connection or URL in Settings.inc' or '' )
		rain:bang( 'setOption', 'MeterNews' .. i, 'ToolTipText', '' )
	end

	rain:bang( 'updateMeterGroup', 'RSS' )
	rain:bang( 'redraw' )
end


local function UpdateFeedButtons()
	local accent = rain:var( 'AccentColor' ) or '235,168,68'
	local s      = S.scale or 1.0
	local ell    = string.format( 'Ellipse %.2f,%.2f,%.2f', 10 * s, 10 * s, 9.5 * s )

	for i = 1, 7 do
		local name = rain:var( 'Feed' .. i .. 'Name' ) or ( 'Feed ' .. i )

		if i == S.activeFeed then
			rain:bang( 'setOption', 'MeterFeedBtnBg' .. i, 'Shape', ell .. ' | Fill Color ' .. accent .. ',255 | StrokeWidth 0' )
			rain:bang( 'setOption', 'MeterFeedBtnTxt' .. i, 'FontColor', '255,255,255,255' )
			rain:bang( 'setOption', 'MeterFeedBtnTxt' .. i, 'FontWeight', '700' )

		else
			rain:bang( 'setOption', 'MeterFeedBtnBg' .. i, 'Shape', ell .. ' | Fill Color 255,255,255,225 | StrokeWidth 0' )
			rain:bang( 'setOption', 'MeterFeedBtnTxt' .. i, 'FontColor', '28,32,40,255' )
			rain:bang( 'setOption', 'MeterFeedBtnTxt' .. i, 'FontWeight', '600' )
		end

		rain:bang( 'setOption', 'MeterFeedBtnTxt' .. i, 'ToolTipText', name )
	end

	rain:bang( 'updateMeterGroup', 'FeedNav' )
end


--- Selects a feed (1..7, wraps around) and loads it.
-- @param (number) idx
local function SelectFeed( idx )
	idx = tonumber( idx ) or 1
	if idx < 1 then
		idx = 7
	end

	if idx > 7 then
		idx = 1
	end

	S.activeFeed     = idx
	S.rssRotateTicks = 0
	S.rssToken       = S.rssToken + 1
	local token     = S.rssToken

	rain:var( 'ActiveFeed', idx, S.settingsFile )

	local feedName = rain:var( 'Feed' .. idx .. 'Name' ) or ( 'Feed ' .. idx )
	local feedUrl  = rain:var( 'Feed' .. idx .. 'URL' )

	rain:bang( 'setOption', 'MeterFeedTitle', 'Text', feedName )
	rain:bang( 'setOption', 'MeterFeedStatus', 'Text', 'Updating...' )
	UpdateFeedButtons()

	if not feedUrl then
		S.rssLoading  = false
		S.feedSiteUrl = ''
		rain:bang( 'setOption', 'MeterFeedStatus', 'Text', 'No URL set' )

		for i = 1, 10 do
			S.articleUrls[ i ] = nil
			rain:bang( 'setOption', 'MeterNews' .. i, 'Text', ( i == 1 ) and ( 'Set Feed' .. idx .. 'URL in Settings.inc' ) or '' )
			rain:bang( 'setOption', 'MeterNews' .. i, 'ToolTipText', '' )
		end

		rain:bang( 'updateMeterGroup', 'RSS' )
		rain:bang( 'redraw' )
		return
	end

	S.rssLoading      = true
	S.rssLoadingTicks = 0
	rain:bang( 'updateMeterGroup', 'RSS' )
	rain:bang( 'redraw' )

	Get( tostring( feedUrl ), UA_BROWSER, function( response )
		if token ~= S.rssToken then
			return
		end

		if response.ok then
			OnRSSLoaded(( response:xml() ))
			return
		end

		LogFetchError( 'rss-' .. idx, response )
		OnRSSError()
	end)
end


local function RotateNextConfiguredFeed()
	for step = 1, 7 do
		local cand = (( S.activeFeed - 1 + step ) % 7 ) + 1
		if rain:var( 'Feed' .. cand .. 'URL' ) then
			SelectFeed( cand )
			return
		end
	end

	SelectFeed( S.activeFeed )
end


local function PrevFeed()
	SelectFeed( S.activeFeed - 1 )
end


local function NextFeed()
	SelectFeed( S.activeFeed + 1 )
end


--- Opens a URL with Rainmeter, only when it is a plain http(s) address.
-- @param (string) url
local function OpenUrl( url )
	if type( url ) ~= 'string' or not url:match( '^https?://' ) or url:find( '[%s"%[%]]' ) then
		return
	end

	rain:bang( 'execute', '["' .. url .. '"]' )
end


--- Opens the article of a headline row.
-- @param (number) idx - 1..10
local function OpenArticle( idx )
	OpenUrl( S.articleUrls[ tonumber( idx ) ])
end


--- Opens the site of the active feed.
local function OpenFeedSite()
	OpenUrl( S.feedSiteUrl )
end


local function UpdateRotateButton()
	local accent = rain:var( 'AccentColor' ) or '235,168,68'

	if S.rssRotateMin > 0 then
		rain:bang( 'setOption', 'MeterRotateBtn', 'Text', string.format( 'Auto %dm', S.rssRotateMin ))
		rain:bang( 'setOption', 'MeterRotateBtn', 'FontColor', accent .. ',240' )
		rain:bang( 'setOption', 'MeterRotateBtn', 'ToolTipText', string.format( 'Auto-rotating feeds every %d min (Left-click: pause | Right-click: set minutes)', S.rssRotateMin ))

	else
		rain:bang( 'setOption', 'MeterRotateBtn', 'Text', 'Auto Off' )
		rain:bang( 'setOption', 'MeterRotateBtn', 'FontColor', '255,255,255,125' )
		rain:bang( 'setOption', 'MeterRotateBtn', 'ToolTipText', 'Auto-rotate paused (Left-click: resume | Right-click: set minutes)' )
	end

	rain:bang( 'updateMeter', 'MeterRotateBtn' )
end


--- Keeps the rotation interval in memory (used by the input box) and on disk.
local function SaveRotateInterval()
	rain:var( 'RSSRotateMinutes', S.rssRotateMin )
	rain:var( 'RSSRotateMinutes', S.rssRotateMin, S.settingsFile )
end


--- Pauses / resumes the automatic feed rotation.
local function ToggleRSSRotate()
	if S.rssRotateMin > 0 then
		S.lastNonZeroRotateMin = S.rssRotateMin
		S.rssRotateMin         = 0

	else
		S.rssRotateMin = ( S.lastNonZeroRotateMin > 0 ) and S.lastNonZeroRotateMin or 15
	end

	S.rssRotateTicks = 0
	SaveRotateInterval()
	UpdateRotateButton()
	rain:bang( 'redraw' )
end


--- InputText handler: rotation interval in minutes (0 = off, max 1440).
local function OnRotateIntervalInput()
	local mins = tonumber( tostring( rain:var( 'InputBuffer' )):match( '%d+' ))
	if not mins then
		return
	end

	S.rssRotateMin = math.floor( math.min( 1440, math.max( 0, mins )))
	if S.rssRotateMin > 0 then
		S.lastNonZeroRotateMin = S.rssRotateMin
	end

	S.rssRotateTicks = 0
	SaveRotateInterval()
	UpdateRotateButton()
	rain:bang( 'redraw' )
end

return {
	SelectFeed = SelectFeed,
	PrevFeed = PrevFeed,
	NextFeed = NextFeed,
	OpenArticle = OpenArticle,
	OpenFeedSite = OpenFeedSite,
	ToggleRSSRotate = ToggleRSSRotate,
	OnRotateIntervalInput = OnRotateIntervalInput,
	UpdateRotateButton = UpdateRotateButton,
	RotateNextConfiguredFeed = RotateNextConfiguredFeed
}
