--- Multi-format RSS/Atom feed viewer for a Rainmeter skin.
--
-- Fetches a feed, normalizes up to N entries (RSS 2.0, RSS 1.0/RDF or Atom)
-- and lists them inside a Trident webview, one row per article: picture,
-- title, author and date. A click opens the article in the default browser.
-- N defaults to 5 and can be set with the skin variable `FeedMax`.
--
-- `refreshFeed` is exposed so the skin can call it from any action.
--
-- The webview follows the skin zoom: it is sized in screen pixels, so it is
-- recreated whenever `rain:scale()` changes.
--
-- Security: feed values are untrusted. No feed HTML reaches the page, only
-- escaped text, and only `http`/`https` addresses are linked, loaded or opened.
--
-- The format handling (root-element detection and per-field fallback chains)
-- follows the general approach documented in onikun94/obsidian-local-rss
-- (0BSD). No source code was copied from that project.
--
-- @script rssfeed
-- @license GPL-2.0-only
-- @copyright 2026 F4Jonatas

--[[
SPDX-License-Identifier: GPL-2.0-only

Copyright (C) 2026 F4Jonatas

This program is free software; you can redistribute it and/or modify it
under the terms of the GNU General Public License version 2 as published
by the Free Software Foundation.

This program is distributed in the hope that it will be useful, but
WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY
or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License
for more details.

You should have received a copy of the GNU General Public License along
with this program; if not, write to the Free Software Foundation, Inc.,
51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
]]


local depot   = require( 'depot' )
local fetch   = require( 'fetch' )
local glass   = require( 'glass' )
local meter   = require( 'meter' )
local time    = require( 'datetime.time' )
local trident = require( 'webview.trident' )


--- Default feed URL, used when the skin does not provide one.
-- @field FEED_URL
local FEED_URL = 'https://uxplanet.org/feed'

--- Default maximum number of entries rendered.
-- Can be overridden by the skin variable `FeedMax`.
-- @field DEFAULT_MAX_ITEMS
local DEFAULT_MAX_ITEMS = 5

--- Hard upper bound for the entry limit.
-- @field ABSOLUTE_MAX_ITEMS
local ABSOLUTE_MAX_ITEMS = 50

--- Longest summary shown in the tooltip of a row, in bytes.
-- @field SUMMARY_MAX
local SUMMARY_MAX = 220

-- Webview geometry in skin units (100% zoom).
local VIEW = {
	left   = 1,
	top    = tonumber( rain:var( 'MARGIN_TOP' )),
	width  = rain:var( 'WIDTH' ) - 1,
	height = tonumber( rain:var( 'HEIGHT' )),
	radius = 12,
}

local dp = depot()

local browser           -- current webview
local viewScale         -- scale used to create it
local content           -- HTML of the list, or of the error message
local channel     = ''  -- feed title shown in the header
local busy        = false
local loaded      = false -- a list was built at least once
local dirty       = false -- `content` still has to be painted
local scrollReady = false -- scrollbar already created


if dp:get( 'glass', true ) then
	glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })
end


--- Trim leading and trailing whitespace.
-- @tparam string s Input string.
-- @treturn string Trimmed string.
local function trim( s )
	return ( s:gsub( '^%s+', '' ):gsub( '%s+$', '' ))
end


local ESCAPES = {
	['&'] = '&amp;',
	['<'] = '&lt;',
	['>'] = '&gt;',
	['"'] = '&quot;',
	["'"] = '&#39;',
}


--- Escape a value for use inside an HTML attribute or element.
-- @tparam string s Raw value.
-- @treturn string Escaped value.
local function escape( s )
	return ( s:gsub( '[&<>"\']', ESCAPES ))
end


--- Escape feed text for display. Feeds often hold entities (`&#8217;`), so
-- complete ones are kept to avoid showing them literally.
-- @tparam string s Raw text.
-- @treturn string Text that cannot open tags or close attributes.
local function escape_text( s )
	s = s:gsub( '&(#?%w+;)', '\1%1' )
	return ( escape( s ):gsub( '\1', '&' ))
end


--- Check whether an address may be linked, loaded and opened.
-- @tparam string url Address.
-- @treturn boolean `true` for `http`/`https` without spaces or quotes.
local function is_web_url( url )
	return url:match( '^[Hh][Tt][Tt][Pp][Ss]?://[^%s"\'<>\\]+$' ) ~= nil
end


--- Build an XPath that matches nested children by local name.
-- Using local-name() makes the lookup independent of namespace prefixes
-- (content:encoded, dc:creator, atom:link, ...).
-- @tparam string ... One or more element names, outermost first.
-- @treturn string XPath relative to the context node.
local function ln( ... )
	local parts = {}
	for _, name in ipairs{ ... } do
		parts[#parts + 1] = '*[local-name()="' .. name .. '"]'
	end
	return table.concat( parts, '/' )
end


--- Return the text of the first path that yields a non-empty value.
-- Errors raised by the XML library are swallowed and treated as "not found".
-- @param node XML node used as the XPath context.
-- @tparam {string,...} paths XPath expressions, tried in order.
-- @treturn string Trimmed text, or an empty string if nothing matched.
local function pick( node, paths )
	for _, path in ipairs( paths ) do
		local ok, found = pcall( function() return node:select_single( path ) end )
		if ok and found then
			local ok2, text = pcall( function() return found:text() end )
			if ok2 and type( text ) == 'string' then
				text = trim( text )
				if text ~= '' then
					return text
				end
			end
		end
	end
	return ''
end


--- Field fallback chains (first non-empty wins).
-- Covers RSS 2.0, RSS 1.0 (RDF) and Atom.
local FIELDS = {
	title   = { ln( 'title' ) },
	link    = { ln( 'link' ) },
	creator = { ln( 'creator' ), ln( 'author' ), ln( 'author', 'name' ), ln( 'contributor', 'name' ) },
	body    = { ln( 'encoded' ), ln( 'content' ), ln( 'description' ), ln( 'summary' ) },
	date    = { ln( 'pubDate' ), ln( 'published' ), ln( 'updated' ), ln( 'date' ) },
}

--- Feed title paths, relative to the document root.
local CHANNEL_TITLE = { ln( 'channel', 'title' ), ln( 'title' ) }

--- Atom keeps the address of the article in an attribute.
local ATOM_LINK = ln( 'link' ) .. '[@href and (not(@rel) or @rel="alternate")]'


--- Return the article address of an entry.
-- @param item XML node of the entry.
-- @treturn string Address, or an empty string.
local function pick_link( item )
	local ok, href = pcall( function()
		local node = item:select_single( ATOM_LINK )
		return node and node:attribute( 'href' )
	end )

	if ok and href and href ~= '' then
		return trim( href )
	end

	return pick( item, FIELDS.link )
end


--- Return the address of the small version of a picture. Medium serves its
-- pictures resized: 160x112 is twice the thumbnail of styles.css, so it stays
-- sharp up to 200% zoom. Other servers have no common way to ask for a size.
-- @tparam string url Picture address.
-- @treturn string Address of the small version, or `url`.
local function thumbnail( url )
	local host = url:match( '^https?://([^/]+)/' )

	if host ~= 'cdn-images-1.medium.com' and host ~= 'miro.medium.com' then
		return url
	end

	-- Medium picture names start with a digit and `*`.
	local name = url:match( '/(%d%*[^/?#]+)' )

	return name and 'https://miro.medium.com/v2/resize:fill:160:112/' .. name or url
end


--- Find the first picture of an entry, skipping tracking pixels.
-- @tparam string body Entry HTML.
-- @treturn string `http`/`https` address, or an empty string.
local function pick_image( body )
	for tag in body:gmatch( '<[Ii][Mm][Gg]%f[%s/][^>]*>' ) do
		local src = tag:match( '%s[Ss][Rr][Cc]%s*=%s*"([^"]*)"' )
			or tag:match( "%s[Ss][Rr][Cc]%s*=%s*'([^']*)'" )
		local pixel = tag:match( '%s[Ww][Ii][Dd][Tt][Hh]%s*=%s*["\']?1["\'%s/>]' )

		if src and not pixel then
			src = src:gsub( '&amp;', '&' )

			if is_web_url( src ) then
				return thumbnail( src )
			end
		end
	end

	return ''
end


--- Remove the tags of an HTML fragment and collapse whitespace.
-- @tparam string html HTML fragment.
-- @treturn string Text.
local function plain( html )
	return trim(( html:gsub( '<[^>]*>', ' ' ):gsub( '%s+', ' ' )))
end


--- Return the first paragraph of an entry as text.
-- @tparam string body Entry HTML.
-- @treturn string Summary, possibly empty.
local function pick_summary( body )
	local text = ''

	for paragraph in body:gmatch( '<[Pp]%f[%s>][^>]*>(.-)</[Pp]%s*>' ) do
		text = plain( paragraph )

		if text ~= '' then
			break
		end
	end

	if text == '' then
		text = plain( body )
	end

	if #text > SUMMARY_MAX then
		-- Cut at the last space, so no character or entity is split.
		text = ( text:sub( 1, SUMMARY_MAX ):match( '^(.*)%s' ) or '' ) .. '…'
	end

	return text
end


--- Normalized feed entry.
-- @table Entry
-- @field channel string Feed title.
-- @field title   string Entry title (plain text).
-- @field link    string Article address as found in the feed.
-- @field creator string Author name (plain text).
-- @field date    string Publication date as found in the feed.
-- @field image   string Picture address, or an empty string.
-- @field summary string First paragraph (plain text).

--- Resolve how many entries should be rendered.
-- Reads the skin variable `FeedMax` when available; otherwise (or when the
-- value is not a positive number) falls back to DEFAULT_MAX_ITEMS. The result
-- is clamped to ABSOLUTE_MAX_ITEMS.
-- @treturn number Integer limit, at least 1.
local function get_limit()
	local ok, value = pcall( function() return rain:var( 'FeedMax' ) end )
	local n = ok and tonumber( value ) or nil

	if not n or n < 1 then
		n = DEFAULT_MAX_ITEMS
	end

	return math.min( math.floor( n ), ABSOLUTE_MAX_ITEMS )
end


--- Parse a feed document and return up to `limit` entries.
-- Supports RSS 2.0 (rss), RSS 1.0 (rdf:RDF) and Atom (feed). Entries are
-- returned in feed order (usually newest first). Entries with neither a
-- title nor content are skipped and do not count toward the limit.
-- @param doc XML document returned by the fetch module.
-- @tparam number limit Maximum number of entries to return.
-- @treturn {Entry,...}|nil List of normalized entries, or nil on failure.
-- @treturn string|nil Error message when the first return value is nil.
local function parse_feed( doc, limit )
	local root = doc:root()
	if not root then
		return nil, 'Empty document.'
	end

	local rootName = tostring( root:name() ):lower()
	local known = rootName == 'rss' or rootName == 'feed' or rootName:match( 'rdf$' )
	if not known then
		return nil, 'Unsupported feed. Root found: ' .. rootName
	end

	local ok, nodes = pcall( function()
		return doc:select( '//*[local-name()="item" or local-name()="entry"]' )
	end )
	if not ok or not nodes then
		return nil, 'No articles found.'
	end

	local title   = pick( root, CHANNEL_TITLE )
	local entries = {}

	for item in nodes:iter() do
		local body  = pick( item, FIELDS.body )
		local entry = {
			channel = title,
			title   = pick( item, FIELDS.title ),
			link    = pick_link( item ),
			creator = pick( item, FIELDS.creator ),
			date    = pick( item, FIELDS.date ),
			image   = pick_image( body ),
			summary = pick_summary( body ),
		}

		if entry.title ~= '' or entry.summary ~= '' then
			entries[#entries + 1] = entry
			if #entries >= limit then
				break
			end
		end
	end

	if #entries == 0 then
		return nil, 'No articles found.'
	end

	return entries
end


local MONTHS = { 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec' }

local MONTH_NUMBER = {}
for number, name in ipairs( MONTHS ) do
	MONTH_NUMBER[ name ] = number
end


--- Parse an ISO 8601 (Atom) or RFC 822 (RSS) date. Named time zones are
-- read as UTC.
-- @tparam string value Date as found in the feed.
-- @treturn number|nil Unix timestamp.
local function parse_date( value )
	local day, month, year, hour, min, sec, zone =
		value:match( '(%d%d?)%s+(%a%a%a)%a*%s+(%d%d%d%d)%s+(%d%d):(%d%d):?(%d*)%s*(%S*)' )

	if day then
		month = MONTH_NUMBER[ month ]

		if not month then
			return nil
		end

		if not zone:match( '^[+-]%d%d%d%d$' ) then
			zone = 'Z'
		end

		value = string.format( '%s-%02d-%02dT%s:%s:%02d%s',
			year, month, tonumber( day ), hour, min, tonumber( sec ) or 0, zone )
	end

	local ok, stamp = pcall( time.totime, value )
	return ok and stamp or nil
end


--- Format the date of a row: hour and minute for today, day and month before,
-- with the year when it is not the current one.
-- @tparam number|nil stamp Unix timestamp.
-- @treturn string Short label, empty without a date.
local function short_date( stamp )
	if not stamp then
		return ''
	end

	if os.date( '%Y%j', stamp ) == os.date( '%Y%j' ) then
		return os.date( '%H:%M', stamp )
	end

	local label = os.date( '%d', stamp ) .. ' ' .. MONTHS[ tonumber( os.date( '%m', stamp )) ]

	if os.date( '%Y', stamp ) ~= os.date( '%Y' ) then
		label = label .. ' ' .. os.date( '%Y', stamp )
	end

	return label
end


--- Convert one entry into a row of the list.
-- @tparam Entry entry Normalized entry.
-- @treturn string HTML of the row.
local function render_entry( entry )
	local meta = {}

	if entry.creator ~= '' then
		meta[#meta + 1] = escape_text( entry.creator )
	end

	local date = short_date( parse_date( entry.date ))
	if date ~= '' then
		meta[#meta + 1] = date
	end

	local thumb = '<span class="thumb"></span>'
	if entry.image ~= '' then
		thumb = '<span class="thumb" style="background-image: url(&quot;' ..
			escape( entry.image ) .. '&quot;)"></span>'
	end

	local tag, href = 'div', ''
	if is_web_url( entry.link ) then
		tag, href = 'a', ' href="' .. escape( entry.link ) .. '"'
	end

	local title   = entry.title   ~= '' and entry.title   or entry.summary
	local tooltip = entry.summary ~= '' and entry.summary or entry.title

	return string.format(
		'<%s class="row"%s title="%s">%s<span class="text">' ..
		'<span class="title">%s</span><span class="meta">%s</span></span></%s>',
		tag, href, escape_text( tooltip ), thumb,
		escape_text( title ), table.concat( meta, ' &#183; ' ), tag )
end


--- Convert a list of entries into the HTML for the #main element.
-- @tparam {Entry,...} entries Normalized entries.
-- @treturn string Concatenated rows, in order.
local function render( entries )
	local out = {}
	for i, entry in ipairs( entries ) do
		out[i] = render_entry( entry )
	end
	return table.concat( out )
end


--- Show a text beside the skin title.
-- @tparam string text Text of the header.
local function set_subtitle( text )
	-- Characters that Rainmeter would read as variables or section values.
	meter( 'channel' ):text(( text:gsub( '&amp;', '&' ):gsub( '[%c"#%[%]]', '' ))):update()
	rain:bang( 'redraw' )
end


--- End a refresh. A failure keeps the previous list; without one, the message
-- is shown inside the webview.
-- @param[opt] err Error value.
local function finish( err )
	busy = false

	if err then
		print.error( 'Feed update failed: ' .. tostring( err ))

		if loaded then
			set_subtitle( 'Update failed' )
			return
		end

		-- The `file:line` prefix is only useful in the log.
		local message = ( tostring( err ):gsub( '^.-:%d+: ', '' ))
		content = '<div class="notice">' .. escape( message ) .. '</div>'
		dirty   = true
	end

	set_subtitle( channel )
end


--- Handle the downloaded feed. Raises on any failure.
-- @param response Response from `fetch.async`.
local function on_response( response )
	-- `error` is empty for HTTP responses, only `status` tells what happened.
	assert( response.ok, 'Error retrieving the feed: ' ..
		( response.status > 0 and 'HTTP ' .. response.status or tostring( response.error )))

	-- Do not rely on Content-Type: servers send application/rss+xml,
	-- application/atom+xml, text/xml, etc. Detect the format by root element.
	local doc, perr = response:xml()
	assert( doc, 'Error parsing: ' .. tostring( perr ))

	local entries, ferr = parse_feed( doc, get_limit() )
	assert( entries, ferr )

	content = render( entries )
	channel = entries[1].channel
	loaded  = true
	dirty   = true
end


--- Start an asynchronous refresh of the feed. Does nothing while one is
-- already running.
-- @treturn boolean `true` when a request was started.
function refreshFeed()
	if busy then
		return false
	end

	busy = true
	set_subtitle( 'Updating…' )

	local ok, err = pcall( function()
		fetch.async( FEED_URL ):send( function( self, response )
			local okR, errR = pcall( on_response, response )
			finish( not okR and errR or nil )
		end )
	end )

	if not ok then
		finish( err )
		return false
	end

	return true
end


--- Zooms the whole page once: the body keeps the 100% size (`%d` = base
-- width) and is enlarged to fill the window. It is positioned so the absolutely
-- positioned elements of the scrollbar are zoomed with it.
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

-- The steps match the 75px rows of styles.css.
local SCROLL_INIT = [[
	legacyScroll.scrollbar( 'main', {
		width: 5, height: document.body.clientHeight, buttons: false, autoHide: true,
		colorTrack: '#1c1c1f', colorThumb: '#4a4a52',
		wheelStep: 75, keyStep: 75, pageOverlap: 75
	});
]]

-- Rebinds the scrollbar to the new content; creates it when it does not exist.
local SCROLL_UPDATE = [[
	if ( !legacyScroll.update( 'main' )) {
]] .. SCROLL_INIT .. [[
	}
]]


--- Returns the effective skin scale (DPI x zoom).
-- @treturn number Scale, 1 when unavailable.
local function skin_scale()
	return rain:scale() or 1
end


--- Create the webview hosting ./web/index.html, sized for the current scale.
local function create_browser()
	viewScale = skin_scale()

	--- Convert skin units to screen pixels.
	local function px( value )
		return math.floor( value * viewScale + 0.5 )
	end

	local err

	browser, err = trident.create({
		url          = './web/index.html',
		width        = px( VIEW.width ),
		height       = px( VIEW.height ),
		left         = px( VIEW.left ),
		top          = px( VIEW.top ),
		sanitize     = false,
		cornerRadius = px( VIEW.radius ),
		contextMenu  = false,

		callback = function( self, event )
			if event.type == 'navigate' then
				if is_web_url( tostring( event.data )) then
					rain:bang( event.data )
				end

				return false -- block default navigation
			end
		end
	})

	if not browser then
		print.error( 'Webview not created: ' .. tostring( err ))
	end
end


--- Write `content` into the page. Keeps `dirty` set while the page is still
-- loading, so the next update tries again.
local function paint()
	local ok, main = pcall( function()
		return browser.document.getElementById( 'main' )
	end )

	-- The page zoom needs the final size of the window.
	if not ok or not main or browser.document.readyState ~= 'complete' then
		return
	end

	browser:execScript( PAGE_ZOOM:format( VIEW.width ))
	main.innerHTML = content
	browser:execScript( scrollReady and SCROLL_UPDATE or SCROLL_INIT )

	scrollReady = true
	dirty       = false
end


create_browser()


function rain:init()
	refreshFeed()
end


function rain:update( au, dt )
	if skin_scale() ~= viewScale then
		if browser then
			browser:quit()
		end

		create_browser()
		scrollReady = false
		dirty       = content ~= nil
		return -- the new page is painted on a later tick
	end

	if dirty then
		local ok, err = pcall( paint )

		if not ok then
			print.error( 'paint failed: ' .. tostring( err ))
			dirty = false
		end
	end
end
