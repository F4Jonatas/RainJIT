--- Rainmeter Forum feed viewer.
-- Fetches the Atom feed asynchronously, parses it and renders the entries into
-- the embedded Trident webview. `refreshFeed` is exposed so the skin can call
-- it from any action to force a refresh. Failures are logged as errors and,
-- while no feed was ever loaded, shown in the webview.
--
-- Performance notes:
--   * Download runs through `fetch.async`, so the skin never waits on the network.
--   * Entries are built in small batches, one batch per `rain:update` tick.
--   * The DOM is replaced only when the feed signature changes.
--   * The custom scrollbar is created once per webview; later refreshes only
--     call `legacyScroll.update` (requires legacyScroll >= 0.1.3).
--
-- Zoom: the webview is sized in screen pixels, so it is recreated whenever
-- `rain:scale()` (DPI x skin zoom) changes and the feed is painted again.
--
-- Security: feed values are untrusted. They are inserted as plain text and only
-- `http`/`https` addresses are linked or opened.
--
-- Depot keys: forum_watch (forum names separated by `|`), glass,
--             forum_max (30), batch (10), reload (300), debug (false).
--
-- SPDX-License-Identifier: GPL-2.0-only
-- @license GPL v2.0 License
-- @copyright (c) Jonatas Peclat
--
-- This program is free software; you can redistribute it and/or modify
-- it under the terms of the GNU General Public License as published by
-- the Free Software Foundation; version 2 of the License.
--
-- This program is distributed in the hope that it will be useful,
-- but WITHOUT ANY WARRANTY; without even the implied warranty of
-- MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
-- GNU General Public License for more details.
--
-- You should have received a copy of the GNU General Public License along
-- with this program; if not, write to the Free Software Foundation, Inc.,
-- 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
--
-- Third-party components: the required modules (depot, fetch, glass, array,
-- datetime.*, webview.trident) and the files under ./web (e.g. legacyScroll)
-- keep their own licenses and MUST be GPL v2.0 compatible; replace, relicense
-- or isolate any that are not.

local depot   = require( 'depot' )
local fetch   = require( 'fetch' )
local glass   = require( 'glass' )
local array   = require( 'array' )
local time    = require( 'datetime.time' )
local trident = require( 'webview.trident' )

local dp         = depot()
local maxEntries = dp:get( 'forum_max', 30 )
local batchSize  = dp:get( 'batch', 10 )
local reload     = dp:get( 'reload', 300 )
local debugOn    = dp:get( 'debug', false )

local RETRY      = 60 -- seconds before retrying after a failure

local FEED_URL = 'https://forum.rainmeter.net/feed.php'

local headers = {
	['User-Agent'] = 'Rainmeter WebParser plugin'
}

local RATE = 16000

if dp:get( 'glass', true ) then
	glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })
end


-- Webview geometry in skin units (100% zoom).
local VIEW = {
	left   = 1,
	top    = 45,
	width  = rain:var( 'WIDTH'  ) - 1,
	height = tonumber( rain:var( 'HEIGHT' )),
	radius = 12,
}

local browser     -- current webview
local viewScale   -- scale used to create it



--- Reads the highlighted forums from the depot.
-- @return (table) Forum names.
local function readWatch()
	local value = dp:get( 'forum_watch', nil, true )

	if not value then
		return { 'Lua Scripting', 'Community Plugins & Addons' }
	end

	local list = {}

	for name in value:gmatch( '[^|]+' ) do
		list[ #list + 1 ] = name:match( '^%s*(.-)%s*$' )
	end

	return list
end

local watch = readWatch()



--- Checks whether an address may be linked and opened.
-- @param (string) url - Address.
-- @return (boolean) `true` for `http`/`https` without spaces or quotes.
local function isWebURL( url )
	return url:match( '^[Hh][Tt][Tt][Pp][Ss]?://[^%s"]+$' ) ~= nil
end



--- Returns the effective skin scale (DPI x zoom).
-- @return (number) Scale, `1` when unavailable.
local function skinScale()
	return rain:scale() or 1
end



--- Converts skin units to screen pixels.
-- @param (number) value - Value in skin units.
-- @param (number) factor - Scale factor.
-- @return (number) Rounded value.
local function scaled( value, factor )
	return math.floor( value * factor + 0.5 )
end



--- Creates the webview sized for the current scale.
local function createBrowser()
	viewScale = skinScale()

	local err

	browser, err = trident.create({
		url          = './web/index.html',
		width        = scaled( VIEW.width,  viewScale ),
		height       = scaled( VIEW.height, viewScale ),
		left         = scaled( VIEW.left,   viewScale ),
		top          = scaled( VIEW.top,    viewScale ),
		sanitize     = false,
		cornerRadius = scaled( VIEW.radius, viewScale ),
		contextMenu  = false,

		callback = function( self, event )
			if event.type == 'navigate' then
				if isWebURL( tostring( event.data )) then
					rain:bang( event.data )
				end

				return false -- block default navigation
			end
		end
	})

	if not browser then
		print.error( 'Webview not created: '.. tostring( err ))
	end
end

createBrowser()


-- Zooms the whole page once, before it has content: the body keeps the 100%
-- size (`%d` = base width) and is enlarged to fill the window. It is positioned
-- so the absolutely positioned elements of the scrollbar are zoomed with it.
local PAGE_ZOOM = [[
	(function() {
		var page = document.documentElement, body = document.body;
		if ( window.pageZoomed || !page.clientWidth ) return;
		window.pageZoomed = true;

		var zoom = page.clientWidth / %d;
		body.style.position = 'relative';
		body.style.overflow = 'hidden';
		body.style.width    = Math.round( page.clientWidth / zoom ) + 'px';
		body.style.height   = Math.round( page.clientHeight / zoom ) + 'px';
		body.style.zoom     = zoom;
	})();
]]

-- The steps match the 60px rows of styles.css.
local SCROLL_INIT = [[
	legacyScroll.scrollbar( 'main', {
		width: 5, height: document.body.clientHeight, buttons: false, autoHide: true,
		colorTrack: '#1c1c1f', colorThumb: '#4a4a52',
		wheelStep: 60, keyStep: 60, pageOverlap: 60
	});
]]

-- Rebinds the scrollbar to the new content (keeps events and scroll position);
-- falls back to creating it when it does not exist yet.
local SCROLL_UPDATE = [[
	if ( !legacyScroll.update( 'main' )) {
]] .. SCROLL_INIT .. [[
	}
]]



--- Safely reads the text of a child node.
-- @param (table) node - Parent node.
-- @param (string) path - Child XPath.
-- @return (string) Text, or `''` when the node is missing.
local function safeText( node, path )
	local child = node:select_single( path )
	return child and child:text() or ''
end



--- Safely reads an attribute of a child node.
-- @param (table) node - Parent node.
-- @param (string) path - Child XPath.
-- @param (string) attr - Attribute name.
-- @return (string) Attribute value, or `''` when the node/attribute is missing.
local function safeAttr( node, path, attr )
	local child = node:select_single( path )
	return child and child:attribute( attr ) or ''
end



--- Strips category prefix and normalizes `Re:` chains in a title.
-- @param (string) title - Raw title.
-- @param (string) category - Category label, used to build the prefix pattern.
-- @return (string) Cleaned title.
local function cleanTitle( title, category )
	if category and category ~= '' then
		local pat = '^%s*'.. category:gsub( '%-', '%%-' ) ..'%s*•%s*'
		title = title:gsub( '&amp;', '&' ):gsub( pat, '' )
	end

	title = title:gsub( '^[Rr][Ee]%s*:%s*[Hh][Ee][Ll][Pp]%s*:', 'Re: ' )

	return title
end



local ESCAPES = {
	['&'] = '&amp;',
	['<'] = '&lt;',
	['>'] = '&gt;',
	['"'] = '&quot;',
	["'"] = '&#39;',
}



--- Escapes a value for use inside an HTML attribute or element.
-- @param (string) text - Raw value.
-- @return (string) Escaped value.
local function escapeHtml( text )
	return ( text:gsub( '[&<>"\']', ESCAPES ))
end



--- Escapes feed text for display. The forum already encodes some characters
-- (e.g. `&quot;`), so complete entities are kept to avoid showing them literally.
-- @param (string) text - Raw text.
-- @return (string) Text that cannot open tags or close attributes.
local function escapeText( text )
	text = text:gsub( '&(#?%w+;)', '\1%1' )
	return ( escapeHtml( text ):gsub( '\1', '&' ))
end



local MONTHS = { 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec' }



--- Formats the time of a row: hour and minute for today, day and month before.
-- @param (number) tstamp - Unix timestamp.
-- @return (string) Short label.
local function shortTime( tstamp )
	if os.date( '%Y%j', tstamp ) == os.date( '%Y%j' ) then
		return os.date( '%H:%M', tstamp )
	end

	return os.date( '%d', tstamp ) ..' '.. MONTHS[ tonumber( os.date( '%m', tstamp )) ]
end



--- Builds the HTML row of one feed entry.
-- @param (table) entry - XML entry node.
-- @return (string) HTML fragment.
local function buildEntry( entry )
	local author    = safeText( entry, 'author/name' )
	local updtext   = safeText( entry, 'updated' )
	local link      = safeAttr( entry, 'link',     'href'   )
	local category  = safeAttr( entry, 'category', 'label'  )
	local topic_url = safeAttr( entry, 'category', 'scheme' )
	local title     = cleanTitle( safeText( entry, 'title' ), category )

	local now    = os.time()
	local tstamp = time.totime( updtext )
	local new    = tstamp >= time.sub( now, 30, 'minutes') and tstamp <= now

	-- `watch` is compared with the raw category, before escaping.
	local marks = ( array.index( watch, category ) and ' watching' or '' ) .. ( new and ' new' or '' )

	-- Most entries are replies: the row drops `Re:`, the tooltip keeps it.
	local short = title:gsub( '^%s*[Rr][Ee]%s*:%s*', '' )
	local full  = os.date( '%Y-%m-%d %H:%M:%S', tstamp )

	link      = isWebURL( link )      and escapeHtml( link )      or '#'
	topic_url = isWebURL( topic_url ) and escapeHtml( topic_url ) or '#'
	title     = escapeText( title )
	short     = escapeText( short )
	category  = escapeText( category )
	author    = escapeText( author )

	return string.format([[
		<div class="row%s">
			<span class="time" title="%s">%s</span>
			<a href="%s" title="%s" class="title">%s</a>
			<div class="meta"><a href="%s" title="%s" class="category">%s</a> &#183; %s</div>
		</div>]],
		marks,
		full, shortTime( tstamp ),
		link, title ..'&#10;'.. category ..' &#183; '.. full, short,
		topic_url, category, category,
		author
	)
end



local busy          = false -- a request or a render job is in progress
local job           = nil   -- pending render job (see `onResponse`)
local lastSignature = nil   -- signature of the latest built content
local content       = nil   -- HTML of the latest built entries
local dirty         = false -- `content` still has to be painted
local scrollReady   = false -- scrollbar already created
local nextRun       = 0     -- timestamp of the next scheduled refresh



--- Ends the current cycle and schedules the next refresh.
-- @param (boolean) ok - Whether the cycle succeeded.
local function finish( ok )
	job     = nil
	busy    = false
	nextRun = os.time() + ( ok and reload or RETRY )
end



--- Ends a failed cycle: logs the error and, while no feed was ever built,
-- shows it in the webview. Previous entries are kept.
-- @param (any) err - Error value.
local function fail( err )
	local message = 'Feed update failed: '.. tostring( err )
	print.error( message )

	if not lastSignature then
		-- The `file:line` prefix is only useful in the log.
		local text = message:gsub( ': .-:%d+: ', ': ', 1 )

		content = '<div class="notice">'.. escapeHtml( text ) ..'</div>'
		dirty   = true
	end

	finish( false )
end



--- Returns the `main` element once the webview has finished loading.
-- @return (table|nil) Element, or `nil` while the page is still loading.
local function getMain()
	local ok, el = pcall( function()
		return browser.document.getElementById( 'main' )
	end )

	return ok and el or nil
end



--- Cheap first pass: reads only link/updated of the newest entries and builds
-- the signature used to detect changes (includes the 30-minute "new" state and
-- the current day, which changes the time labels).
-- @param (table) entries - XML node list.
-- @param (number) n - Number of entries to scan.
-- @return (string) Signature.
local function scan( entries, n )
	local now       = os.time()
	local threshold = time.sub( now, 30, 'minutes' )
	local sig       = { [0] = os.date( '%Y%j', now ) }

	for i = 1, n do
		local entry   = entries:get( i )
		local updtext = safeText( entry, 'updated' )
		local okT, ts = pcall( time.totime, updtext )
		local isNew   = okT and ts and threshold and ts >= threshold and ts <= now

		sig[ i ] = safeAttr( entry, 'link', 'href' ) ..'|'.. updtext ..'|'.. ( isNew and '1' or '0' )
	end

	return table.concat( sig, '\n', 0, n )
end



--- Handles the downloaded feed: parses it and queues the render job.
-- Raises on any failure; the caller is responsible for catching it.
-- @param (table) response - Response from `fetch.async`.
local function onResponse( response )
	local t0 = os.clock()

	-- `error` is empty for HTTP responses, only `status` tells what happened.
	assert( response.ok, 'Error retrieving the XML: '..
		( response.status > 0 and 'HTTP '.. response.status or tostring( response.error )))

	local doc, perr = response:xml()
	assert( doc ~= nil, 'Error parsing: '.. tostring( perr ))

	local root = doc:root()
	assert(
		root:name() == 'rss' or root:name() == 'feed',
		'Invalid feed. Root found: '.. root:name()
	)

	local entries = doc:select( '//entry' )
	local n       = math.min( entries:size(), maxEntries )
	assert( n > 0, 'Feed has no entries; previous content kept' )

	local signature = scan( entries, n )

	if debugOn then
		print( string.format( '[Feed] parse+scan %.0f ms', ( os.clock() - t0 ) * 1000 ))
	end

	if signature == lastSignature then
		finish( true ) -- nothing changed: keep the current DOM
		return
	end

	-- `doc` is kept in the job so the XML nodes stay alive between ticks.
	job = {
		doc       = doc,
		entries   = entries,
		count     = n,
		index     = 1,
		parts     = {},
		signature = signature,
		started   = os.clock(),
	}
end



--- Writes `content` to the webview in a single DOM write. Keeps `dirty` set
-- while the page is still loading, so the next update tries again.
local function paint()
	local main = getMain()

	-- The page zoom needs the final size of the window.
	if not main or browser.document.readyState ~= 'complete' then
		return
	end

	local t0 = os.clock()

	browser:execScript( PAGE_ZOOM:format( VIEW.width ))
	main.innerHTML = content
	browser:execScript( scrollReady and SCROLL_UPDATE or SCROLL_INIT )

	scrollReady = true
	dirty       = false

	if debugOn then
		print( string.format( '[Feed] scale %.2f | dom %.0f ms', viewScale, ( os.clock() - t0 ) * 1000 ))
	end
end



--- Processes one batch of the pending job. On the last batch the HTML is
-- stored and marked to be painted.
-- Raises on failure; the caller is responsible for catching it.
local function renderStep()
	local j    = job
	local last = math.min( j.index + batchSize - 1, j.count )

	for i = j.index, last do
		local okE, htmlE = pcall( buildEntry, j.entries:get( i ))

		if okE then
			j.parts[ #j.parts + 1 ] = htmlE
		else
			print.warn( 'Entry '.. i ..' failed: '.. tostring( htmlE ))
		end
	end

	j.index = last + 1

	if j.index <= j.count then
		return -- more batches pending
	end

	assert( #j.parts > 0, 'No entry could be built; previous content kept' )

	content       = table.concat( j.parts )
	dirty         = true
	lastSignature = j.signature

	if debugOn then
		print( string.format( '[Feed] %d entries | build %.0f ms',
			#j.parts, ( os.clock() - j.started ) * 1000 ))
	end

	finish( true )
end



--- Starts an asynchronous refresh of the feed.
-- The request is non-blocking; parsing and rendering happen later (callback
-- and `rain:update` ticks). Any failure is caught and logged, and the previous
-- contents of the webview are preserved. Does nothing while a cycle is already
-- running or while the webview is still loading (retried on the next update).
-- @return (boolean) `true` when a request was started, `false` otherwise.
function refreshFeed()
	if busy or not getMain() then
		return false
	end

	busy = true

	local ok, err = pcall( function()
		fetch.async( FEED_URL, { headers = headers })
			:send( function( self, response )
				local okR, errR = pcall( onResponse, response )

				if not okR then
					fail( errR )
				end
			end )
	end )

	if not ok then
		fail( err )
		return false
	end

	return true
end



--- Called when the skin is initialized.
function rain:init()
	refreshFeed()
end



--- Periodic callback: follows the skin zoom, drives the render batches, paints
-- pending content and schedules refreshes by wall-clock time.
function rain:update( au, dt )
	if skinScale() ~= viewScale then
		if browser then
			browser:quit()
		end

		createBrowser()
		scrollReady = false
		dirty       = content ~= nil
		return -- the new page is painted on a later tick
	end

	if job then
		local ok, err = pcall( renderStep )

		if not ok then
			fail( err )
		end

	elseif not busy and os.time() >= nextRun then
		refreshFeed()
	end

	if dirty then
		local ok, err = pcall( paint )

		if not ok then
			print.error( 'paint failed: '.. tostring( err ))
			dirty = false
		end
	end
end
