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
-- @module feeds

local html  = require( 'html'        )
local depot = require( 'depot'       )
local meter = require( 'meter'       )
local timer = require( 'timer'       )
local utf8  = require( 'string.utf8' )
local http  = require( 'http'        )
local ui    = require( 'ui'          )
local tips  = require( 'tips'        )
local Get, LogFetchError, UA_BROWSER = http.Get, http.LogFetchError, http.UA_BROWSER

local dp = depot{ skin = 'Lumina' }

-- feeds of the settings file, headlines kept and rows on screen
local FEEDS   = 7
local LIMIT   = 10
local VISIBLE = 6
-- characters of the summary shown in the tooltip
local SUMMARY = 240

local DOT_REST, DOT_HOVER = '255,255,255,16', '255,255,255,48'

local active = 2
-- headlines of the active feed and how many are above the first row
local items = {}
local first = 0
-- message of the first row while there are no headlines
local message = 'Loading headlines...'
local site = ''
-- invalidates late answers of an older request
local token = 0

local rotateMinutes, lastMinutes = 15, 15
local rotation

local view = { news = {}, dots = {}, dotText = {} }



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


--- Day and month of an RSS or Atom date, or nil.
local function DayOf( entry )
	local value = TextOf( entry, 'pubDate' )
	if value == '' then value = TextOf( entry, 'published' ) end
	if value == '' then value = TextOf( entry, 'updated' ) end
	if value == '' then value = TextOf( entry, 'dc:date' ) end

	-- RSS: "Tue, 30 Dec 2026 10:00:00 +0000"
	local day, month = value:match( '(%d%d?) (%a%a%a) %d%d%d%d' )
	if day then
		return tonumber( day ) .. ' ' .. month
	end

	-- Atom and RDF: "2026-12-30T10:00:00Z"
	month, day = value:match( '^%d%d%d%d%-(%d%d)%-(%d%d)' )
	local names = { 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec' }

	if day and names[ tonumber( month )] then
		return tonumber( day ) .. ' ' .. names[ tonumber( month )]
	end
end


--- Start of the description of an entry, or nil.
local function SummaryOf( entry )
	local value = TextOf( entry, 'description' )
	if value == '' then value = TextOf( entry, 'summary' ) end
	if value == '' then value = TextOf( entry, 'content' ) end

	-- Hacker News only has a link to the comments there
	if value == '' or value == 'Comments' then
		return nil
	end

	local short = utf8.sub( value, 1, SUMMARY )
	return short == value and value or short .. '…'
end


--- Reads an RSS 2.0, RSS 1.0 (RDF) or Atom document.
-- @param (userdata|nil) doc - xml.document
-- @return (string, table) feed site, up to `LIMIT` entries
local function ParseFeed( doc )
	local root = doc and doc:root()
	if not root then
		return '', {}
	end

	-- RSS and RDF describe the feed inside <channel>, Atom on the root itself
	local channel = root:select_single( 'channel' ) or root
	local entries = doc:select( '//item | //entry' )
	local list    = {}

	for i = 1, entries:size() do
		local entry = entries:get( i )
		local title = TextOf( entry, 'title' )

		if title ~= '' then
			local link = LinkOf( entry )
			if link == '' then
				link = TextOf( entry, 'guid' )
			end

			list[ #list + 1 ] = { title = title, link = link, date = DayOf( entry ), summary = SummaryOf( entry )}
			if #list >= LIMIT then break end
		end
	end

	return LinkOf( channel ), list
end


local function FeedName( index )
	return tostring( rain:var( 'Feed' .. index .. 'Name' ) or ( 'Feed ' .. index ))
end


local function Status( text )
	view.status:text( text )
	ui.commit( 'news' )
end


--- Draws the headlines from `first` on, and the scrollbar.
local function RenderList()
	for i = 1, VISIBLE do
		local item = items[ first + i ]
		view.news[ i ]:text( item and item.title or ( i == 1 and message or '' ))
	end

	local track = tonumber( rain:var( 'NEWS_TRACK' )) or 136
	local shown = #items > VISIBLE

	view.scroll:option( 'Shape', string.format(
		'Rectangle 0,0,3,%.2f,1.5 | Fill Color 255,255,255,%d | StrokeWidth 0',
		track, shown and 20 or 0
	))

	view.scroll:option( 'Shape2', string.format(
		'Rectangle 0,%.2f,3,%.2f,1.5 | Fill Color 255,255,255,%d | StrokeWidth 0',
		shown and track * first / #items or 0, shown and track * VISIBLE / #items or 0, shown and 110 or 0
	))

	ui.commit( 'news' )
end


local function PaintDots()
	for i = 1, FEEDS do
		view.dots[ i ]:fill( i == active and ( ui.accent .. ',255' ) or DOT_REST )
		view.dotText[ i ]:fontcolor( i == active and '20,20,20' or ui.muted )
	end
end


--- Requests the active feed. Headlines of the same feed stay until the answer.
local function Fetch()
	token = token + 1

	local current = token
	local index = active
	local url = rain:var( 'Feed' .. index .. 'URL' )

	if not url then
		items, first, site = {}, 0, ''
		message = 'Set Feed' .. index .. 'URL in the settings file'
		Status( 'No URL' )
		RenderList()
		return
	end

	Status( 'Updating...' )

	Get( tostring( url ), UA_BROWSER, function( response )
		if current ~= token then
			return
		end

		if not response.ok then
			LogFetchError( 'rss-' .. index, response )
			message = 'Feed unavailable, check the connection or the settings file'
			Status( 'Offline' )
			RenderList()
			return
		end

		local link, list = ParseFeed(( response:xml() ))
		site, items = link, list
		first = math.max( 0, math.min( first, #items - VISIBLE ))
		message = 'No headlines in this feed'

		Status( os.date( '%H:%M' ))
		RenderList()
	end )
end


--- Selects a feed (1..7, wraps around) and loads it.
-- @param (number) index
local function Select( index )
	active = (( index - 1 ) % FEEDS ) + 1
	items, first, site = {}, 0, ''
	message = 'Loading headlines...'

	dp:set( 'feed', active )

	if rotation then
		rotation:restart()
	end

	view.title:text( FeedName( active ))
	PaintDots()
	RenderList()
	Fetch()
end


local function Rotate()
	for step = 1, FEEDS do
		local candidate = (( active - 1 + step ) % FEEDS ) + 1

		if rain:var( 'Feed' .. candidate .. 'URL' ) then
			Select( candidate )
			return
		end
	end

	Select( active )
end


--- Show the state of the auto-rotation and start or stop its timer.
local function ApplyRotation()
	if rotation then
		rotation:cancel()
		rotation = nil
	end

	if rotateMinutes > 0 then
		rotation = timer.every( rotateMinutes * 60000, Rotate )
		rotation:play()
		view.rotateText:text( 'Auto ' .. rotateMinutes .. 'm' ):fontcolor( ui.accent )

	else
		view.rotateText:text( 'Auto off' ):fontcolor( ui.muted )
	end

	ui.commit( 'news' )
end


local function SaveRotation( minutes )
	rotateMinutes = minutes

	if minutes > 0 then
		lastMinutes = minutes
	end

	ui.save( 'RSSRotateMinutes', minutes )
	ApplyRotation()
end


--- Pauses / resumes the automatic feed rotation.
local function ToggleRotation()
	SaveRotation( rotateMinutes > 0 and 0 or lastMinutes )
end


--- InputText handler: rotation interval in minutes (0 = off, max 1440).
local function OnRotateInput()
	local minutes = tonumber( tostring( rain:var( 'InputBuffer' )):match( '%d+' ))

	if minutes then
		SaveRotation( math.floor( math.min( 1440, minutes )))
	end
end


local function AskRotate()
	ui.ask( 'measureInputRotate' )
end


--- Opens a URL with Rainmeter, only when it is a plain http(s) address.
-- @param (string) url
local function OpenUrl( url )
	if type( url ) ~= 'string' or not url:match( '^https?://' ) or url:find( '[%s"%[%]]' ) then
		return
	end

	rain:bang( '["' .. url .. '"]' )
end


local function Scroll( _, event )
	local step   = event.type == 'wheeldown' and 1 or -1
	local target = math.max( 0, math.min( #items - VISIBLE, first + step ))

	if target == first then
		return
	end

	tips.close()
	first = target
	RenderList()
end


local function HeadlineTip( row )
	local item = items[ first + row ]
	if not item then
		return
	end

	local head = '[' .. tips.escape( FeedName( active )) .. ']{accent}'
	if item.date then
		head = head .. ' [' .. item.date .. ']{muted}'
	end

	local lines = { head }

	if item.summary then
		lines[ #lines + 1 ] = ''
		lines[ #lines + 1 ] = tips.escape( item.summary )
	end

	return table.concat( lines, '\n' ), { title = tips.escape( item.title )}
end


--- Get the meters and give them their mouse actions. Call it from `rain:init()`.
local function Init()
	view.title      = meter( 'feedTitle'  )
	view.status     = meter( 'feedStatus' )
	view.scroll     = meter( 'newsScroll' )
	view.rotateText = meter( 'textRotate' )

	active = math.floor( tonumber( dp:get( 'feed', 2 )) or 2 )
	rotateMinutes = math.max( 0, math.floor( tonumber( rain:var( 'RSSRotateMinutes' )) or 15 ))
	lastMinutes = rotateMinutes > 0 and rotateMinutes or 15

	local function paintTitle( color )
		view.title:fontcolor( color )
		ui.touch( view.title )
	end

	tips.bind( view.title,
		function() return site ~= '' and 'Open the site of the feed' or nil end,
		function() paintTitle( ui.accent ) end,
		function() paintTitle( ui.text ) end
	)
	view.title:event( 'leftup', function()
		OpenUrl( site )
	end )
	view.title:update()

	local card = meter( 'newsCard' )
	card:event( 'wheelup wheeldown', Scroll )
	card:update()

	for i = 1, VISIBLE do
		local row = meter( 'news' .. i )
		view.news[ i ] = row

		local function paint( color )
			row:fontcolor( color )
			ui.touch( row )
		end

		tips.bind( row,
			function() return HeadlineTip( i ) end,
			function() paint( ui.accent ) end,
			function() paint( ui.text ) end
		)
		row:event( 'leftup', function()
			local item = items[ first + i ]
			OpenUrl( item and item.link )
		end )
		row:update()
	end

	for i = 1, FEEDS do
		local dot = meter( 'dot' .. i )
		view.dots[ i ] = dot
		view.dotText[ i ] = meter( 'dotText' .. i )

		tips.bind( dot,
			function() return tips.escape( FeedName( i )) end,
			function()
				if i ~= active then
					dot:fill( DOT_HOVER )
					ui.touch( dot )
				end
			end,
			function()
				if i ~= active then
					dot:fill( DOT_REST )
					ui.touch( dot )
				end
			end
		)
		dot:event( 'leftup', function()
			Select( i )
		end )
		dot:update()
	end

	ui.button( 'btnPrev', function() Select( active - 1 ) end, function() return 'Previous feed' end )
	ui.button( 'btnNext', function() Select( active + 1 ) end, function() return 'Next feed' end )

	local rotate = meter( 'btnRotate' )
	ui.button( 'btnRotate', ToggleRotation, function()
		local state = rotateMinutes > 0 and ( 'Changes the feed every ' .. rotateMinutes .. ' min' ) or 'The feed does not change by itself'
		return state .. '\n\n[Left click]{accent} pause or resume\n[Right click]{accent} set the minutes'
	end )
	rotate:event( 'rightup', AskRotate )
	rotate:update()

	ApplyRotation()

	active = (( active - 1 ) % FEEDS ) + 1
	view.title:text( FeedName( active ))
	PaintDots()
	RenderList()
end


return {
	init          = Init,
	fetch         = Fetch,
	askRotate     = AskRotate,
	onRotateInput = OnRotateInput,
	rotating      = function() return rotateMinutes > 0 end
}
