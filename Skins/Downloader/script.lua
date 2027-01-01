--- Downloader: every download in progress, from aria2 and qBittorrent.
-- New downloads are created with aria2, from a link in the clipboard or from a
-- `.torrent` or `.metalink` file.
--
-- @author F4Jonatas
-- @license GPL v2.0 License

local utf8      = require( 'string.utf8' )
local depot     = require( 'depot' )
local meter     = require( 'meter' )
local glass     = require( 'glass' )
local animate   = require( 'meter.animate' )
local timer     = require( 'timer' )
local lfs       = require( 'lfs' )
local popupmenu = require( 'menu.popupmenu' )
local msgbox    = require( 'winapi.msgbox' )
local Aria2     = require( 'aria2' )
local Qbit      = require( 'qBittorrent' )
local recycle   = require( 'recycle' )
local tips      = require( 'tips' )


local TITLE    = 'Downloader'
local YES      = 6
local STARTING = 'Starting aria2...'

local WIDTH  = rain:var( 'WIDTH' )
local HEADER = rain:var( 'HEADER' )
local ROW_H  = rain:var( 'ROW_H' )
local GAP    = rain:var( 'GAP' )
local PAD    = rain:var( 'PAD' )
local ACCENT = rain:var( 'ACCENT' )
local TEXT   = rain:var( 'TEXT' )
local MUTED  = rain:var( 'MUTED' )
local DANGER = rain:var( 'DANGER' )
local WARN   = rain:var( 'WARN' )
local BACK   = rain:var( 'GLOBALS_DARK_BACKGROUND' )

local GREEN = '60,200,140'

-- cards that the height of the list takes, and meters for the ones on screen,
-- as a scrolled list shows a part of one more
local ROWS     = 5
local SLOTS    = ROWS + 1
local BANNER_H = 40
local EMPTY_H  = 48

-- files listed in an open card
local FILES = 5

-- lines of the open cards on screen
local DETAILS  = 20
local DETAIL_H = 18

local STATUS = {
	downloading = 'Downloading',
	queued      = 'Queued',
	paused      = 'Paused',
	done        = 'Complete',
	error       = 'Error'
}

-- animation of a download that has just finished, in milliseconds
local FINISH = 800

-- card of a download: width and positions inside it
local CARD_W  = WIDTH - PAD * 2
local LINE_Y  = ROW_H - 9
local CHECK_X = PAD + CARD_W - 22
local NAME_X  = PAD + 14

local BUTTON_X = {
	pause  = WIDTH - PAD - 110,
	cancel = WIDTH - PAD - 82,
	expand = WIDTH - PAD - 54
}

local PARTS = {
	'row', 'name', 'info', 'pause', 'pauseGlyph', 'cancel', 'cancelGlyph',
	'expand', 'expandGlyph', 'menu'
}

-- glyphs of Segoe Fluent Icons
local ICON = {
	up     = utf8.char( 0xE70E ),
	down   = utf8.char( 0xE70D ),
	pause  = utf8.char( 0xE769 ),
	play   = utf8.char( 0xE768 ),
	expand = utf8.char( 0xE740 ),
	shrink = utf8.char( 0xE73F )
}


local dp = depot()

local token = dp:get( 'rpc-secret' )

if not token then
	token = Aria2.secret()
	dp:set( 'rpc-secret', token )
end

local folder = dp:get( 'folder', rain:absPath( 'downloads' ))
local data   = rain:absPath( 'data' ):gsub( '[\\/]+$', '' ) .. '\\'


-- only a login that qBittorrent accepted in the settings is sent
local function createQbit()
	local verified = dp:get( 'qbit-verified' )

	return Qbit({
		port      = dp:get( 'qbit-port', 8081 ),
		user      = verified and dp:get( 'qbit-user', nil, true ) or nil,
		password  = verified and dp:get( 'qbit-password', nil, true ) or nil,
		onRefused = function()
			dp:set( 'qbit-verified', false )
		end
	})
end


local aria = Aria2( token )
local qbit = createQbit()

local sources = {
	aria = { client = aria, state = 'loading', items = {}},
	qbit = { client = qbit, state = 'loading', items = {}}
}

local items    = {}
local slots    = {}
local order    = {}
local removed  = {}
local sequence = 0
-- pixels of the list above the visible area, and where the scroll is going
local scrolled, scrollGoal = 0, 0
local expanded = true
local moving, clock = nil, 0
local notice
local noticeTimer

-- progress on screen and where it is going, by download
local shown, start, goal = {}, {}, {}
-- time of the finishing animation, by download
local seen, finishing = {}, {}
-- opacity of the buttons that come with the pointer, by row
local hover = {}
-- cards that are open and their height factors
local opened  = {}
local opening = {}
-- files of the torrents, asked for their tooltip
local fetched, asking = {}, {}

local tweens = {}
local layout


-- values already sent to the meters, so only changes cost a redraw
local cache, dirty = {}, {}


local function set( name, option, value )
	local key = name .. '/' .. option

	if cache[ key ] ~= value then
		cache[ key ] = value
		dirty[ name ] = true
		rain:bang( 'setOption', name, option, value )
	end
end


local function flush( redraw )
	if not next( dirty ) then
		return
	end

	for name in pairs( dirty ) do
		rain:bang( 'updateMeter', name )
	end

	dirty = {}

	if redraw then
		rain:bang( 'redraw' )
	end
end


-- a color `r,g,b[,a]` with its alpha multiplied
local function color( value, alpha )
	local r, g, b, a = tostring( value ):match( '(%d+),%s*(%d+),%s*(%d+),?%s*(%d*)' )

	return ( '%s,%s,%s,%d' ):format( r, g, b, ( tonumber( a ) or 255 ) * alpha + 0.5 )
end


local function lerp( from, to, value )
	return from + ( to - from ) * value
end


-- the color between two `r,g,b`
local function blend( from, to, value )
	local r, g, b = tostring( from ):match( '(%d+),%s*(%d+),%s*(%d+)' )
	local x, y, z = tostring( to ):match( '(%d+),%s*(%d+),%s*(%d+)' )

	return ( '%d,%d,%d' ):format( lerp( r, x, value ), lerp( g, y, value ), lerp( b, z, value ))
end


local function clamp( value )
	return math.max( 0, math.min( 1, value ))
end


local function easeOut( value )
	return 1 - ( 1 - value ) ^ 3
end


-- take a value from `from` to `to`, drawing the skin at each frame. A new tween
-- with the same `id` replaces the running one
local function tween( id, duration, from, to, apply, easing )
	if tweens[ id ] then
		tweens[ id ]:pause()
	end

	local target = {}

	function target:value( value )
		apply( tonumber( value ))
	end

	function target:update()
		layout()
		flush( false )
	end

	tweens[ id ] = animate( target, duration, easing or 'outcubic' )
		:keyframes({ from = { value = from }, to = { value = to }})

	tweens[ id ]:play()
end


local function stopTween( id )
	if tweens[ id ] then
		tweens[ id ]:pause()
		tweens[ id ] = nil
	end
end


local function sizeText( bytes )
	local units = { 'B', 'KB', 'MB', 'GB', 'TB' }
	local unit = 1

	while bytes >= 1024 and unit < #units do
		bytes = bytes / 1024
		unit = unit + 1
	end

	return ( unit == 1 and '%d %s' or '%.1f %s' ):format( bytes, units[ unit ])
end


local function timeText( seconds )
	seconds = math.floor( seconds )

	if seconds >= 3600 then
		return ( '%dh %02dm' ):format( seconds / 3600, seconds % 3600 / 60 )

	elseif seconds >= 60 then
		return ( '%dm %02ds' ):format( seconds / 60, seconds % 60 )
	end

	return seconds .. 's'
end


-- text of a download on a meter, quotes and line breaks would break the bang
local function clean( text )
	return ( tostring( text ):gsub( '"', "'" ):gsub( '[\r\n\t]+', ' ' ))
end


local function percentText( progress )
	return ( '%d%%' ):format( math.floor( clamp( progress ) * 100 ))
end


local function infoText( item )
	local parts = {}
	local percent = percentText( item.progress )

	if item.status == 'error' then
		parts = { item.error and item.error ~= '' and item.error or 'Error' }

	elseif item.metadata then
		parts = { 'Fetching metadata' }

	elseif item.status == 'paused' then
		parts = { 'Paused', percent }

	elseif item.status == 'queued' then
		parts = { 'Queued', percent }

	else
		parts = { percent, sizeText( item.speed ) .. '/s' }
		parts[ #parts + 1 ] = item.eta and timeText( item.eta )
	end

	parts[ #parts + 1 ] = item.source
	return clean( table.concat( parts, '  ·  ' ))
end


-- lines of an open card: what is known about its download
local function detailLines( item )
	local lines = {}

	local function add( label, value )
		lines[ #lines + 1 ] = { label = label, value = value }
	end

	local done, failed = item.status == 'done', item.status == 'error'
	local state = item.metadata and 'Fetching metadata' or STATUS[ item.status ] or item.status

	if not done and not failed and not item.metadata then
		state = state .. '  ·  ' .. percentText( item.progress )
	end

	add( 'Status', state )

	if failed and ( item.error or '' ) ~= '' then
		add( 'Reason', item.error )
	end

	local size = item.size or 0

	if size > 0 then
		add( 'Downloaded', done and sizeText( size )
			or sizeText( size * clamp( item.progress )) .. ' of ' .. sizeText( size ))
	end

	if item.status == 'downloading' and not item.metadata then
		add( 'Speed', sizeText( item.speed ) .. '/s' )
		add( 'Time left', item.eta and timeText( item.eta ) or '—' )
	end

	add( 'Source', item.source )

	if ( item.folder or '' ) ~= '' then
		add( 'Folder', ( item.folder:gsub( '/', '\\' )))
	end

	return lines
end


-- height that the open details add to a card, `final` once they stop moving
local function extraOf( item, final )
	local open = opening[ item.key ] or 0

	if final then
		open = opened[ item.key ] and 1 or 0
	end

	if open <= 0 then
		return 0
	end

	return math.floor(( #detailLines( item ) * DETAIL_H + 10 ) * open + 0.5 )
end


-- height of the list on screen: it follows the number of downloads, not the
-- open cards
local function viewHeight()
	return math.max( 0, math.min( ROWS, #items ) * ( ROW_H + GAP ) - GAP )
end


-- how far the list scrolls
local function maxScroll( final )
	local height = -GAP

	for _, item in ipairs( items ) do
		height = height + ROW_H + extraOf( item, final ) + GAP
	end

	return math.max( 0, height - viewHeight())
end


-- parts of the body, from top to bottom, and the height they take. Only the
-- cards on screen are listed
local function content()
	local list = {}
	local height = 0

	if sources.aria.state == 'off' or sources.aria.state == 'refused' then
		list[ #list + 1 ] = { kind = 'banner' }
		height = BANNER_H
	end

	if #items == 0 then
		if sources.aria.state == 'on' or sources.qbit.state == 'on' or sources.aria.state == 'loading' then
			list[ #list + 1 ] = { kind = 'empty' }
			height = height + EMPTY_H
		end

		return list, height
	end

	local view = viewHeight()
	local y = -math.floor( math.min( scrolled, maxScroll()) + 0.5 )

	for index, item in ipairs( items ) do
		local extra = extraOf( item )

		if y + ROW_H + extra > 0 and y < view then
			list[ #list + 1 ] = { kind = 'row', index = index, y = y, extra = extra }
		end

		y = y + ROW_H + extra + GAP
	end

	return list, height + view + GAP
end

-- height factor of the card, then opacity and offset of each part of the body,
-- at the current time of the animation
local function phase( count )
	if not moving then
		local open = expanded and 1 or 0

		return open, function()
			return open, 0
		end
	end

	if moving == 'open' then
		return easeOut( clamp( clock / 250 )), function( position )
			local alpha = easeOut( clamp(( clock - 180 - ( position - 1 ) * 100 ) / 200 ))
			return alpha, ( 1 - alpha ) * 14
		end
	end

	-- the parts leave from last to first, then the card closes
	local begin = ( count - 1 ) * 80 + 120

	return 1 - easeOut( clamp(( clock - begin ) / 220 )), function( position )
		local gone = clamp(( clock - ( count - position ) * 80 ) / 160 )
		return 1 - gone, gone * 18
	end
end


local function duration( opened, count )
	count = math.max( count, 1 )

	if opened then
		return 180 + ( count - 1 ) * 100 + 200
	end

	return ( count - 1 ) * 80 + 120 + 220
end


-- the thin line of the progress, which ends as the check of a finished download:
-- three points, inside the shape meter of the card
local function markPoints( progress, time )
	if not time then
		local width = CARD_W * progress

		return PAD, LINE_Y, PAD + width / 2, LINE_Y, PAD + width, LINE_Y
	end

	local shrink = easeOut( clamp( time / 500 ))
	local rise   = easeOut( clamp(( time - 200 ) / 300 ))
	local bend   = easeOut( clamp(( time - 500 ) / 300 ))
	local y      = lerp( LINE_Y, ROW_H / 2, rise )

	return
		lerp( lerp( PAD, CHECK_X - 9, shrink ), CHECK_X - 8, bend ), y,
		lerp( lerp( PAD + CARD_W / 2, CHECK_X - 3, shrink ), CHECK_X - 3, bend ), y + 5 * bend,
		lerp( lerp( PAD + CARD_W, CHECK_X + 9, shrink ), CHECK_X + 8, bend ), y - 6 * bend
end


local function drawButton( name, index, top, alpha, glyph )
	local hidden = alpha <= 0 and 1 or 0
	local meterName = name .. index
	local glyphName = name .. 'Glyph' .. index

	set( meterName, 'hidden', hidden )
	set( glyphName, 'hidden', hidden )

	if hidden == 1 then
		return
	end

	-- the expand button has no circle, only an area to click
	local fill = name == 'expand' and '0,0,0,1' or color( '255,255,255,22', alpha )

	set( meterName, 'y', top + ROW_H / 2 - 12 )
	set( meterName, 'shape', ( 'Ellipse 12,12,12 | Fill Color %s | StrokeWidth 0' ):format( fill ))

	set( glyphName, 'y', top + ROW_H / 2 )

	if glyph then
		set( glyphName, 'text', glyph )
	end

	set( glyphName, 'fontColor', color( TEXT .. ',210', alpha ))
end


local function hideRow( index )
	for _, name in ipairs( PARTS ) do
		set( name .. index, 'hidden', 1 )
	end

	stopTween( 'hover' .. index )
	hover[ index ] = 0
end


local function drawRow( index, item, top, alpha, height )
	if not item or alpha <= 0 then
		return hideRow( index )
	end

	local done, failed = item.status == 'done', item.status == 'error'
	local paused = item.status == 'paused'
	local time = done and ( finishing[ item.key ] or FINISH ) or nil
	local settled = done and time >= FINISH
	local over = hover[ index ] or 0

	-- what leaves and what moves while a download finishes
	local quit = done and clamp( time / 250 ) or 0
	local lift = done and easeOut( clamp( time / 300 )) or 0

	local progress = done and 1 or clamp( shown[ item.key ] or item.progress )

	set( 'row' .. index, 'hidden', 0 )
	set( 'row' .. index, 'y', top )
	set( 'row' .. index, 'shape',
		( 'Rectangle %d,0,%d,%d,6 | Fill Color %s | StrokeWidth 0' ):format(
			PAD, CARD_W, height, color( '255,255,255,10', alpha )
		))
	-- the light fill of the progress, cut by the corners of the card
	set( 'row' .. index, 'shape2',
		( 'Rectangle %d,0,%.1f,%d | Fill Color %s | StrokeWidth 0' ):format(
			PAD, CARD_W * progress, height, color( '255,255,255,12', alpha * ( 1 - lift ))
		))
	set( 'row' .. index, 'shape3', ( 'Rectangle %d,0,%d,%d,6' ):format( PAD, CARD_W, height ))
	set( 'row' .. index, 'shape4', 'Combine Shape2 | Intersect Shape3' )

	local ink = failed and DANGER or paused and WARN or ACCENT
	local strength = progress > 0 and alpha or 0

	if done then
		ink = blend( ACCENT, GREEN, easeOut( clamp(( time - 500 ) / 300 )))
		strength = settled and alpha * ( 1 - over ) or alpha
	end

	set( 'row' .. index, 'mark',
		( '%.1f,%.1f | LineTo %.1f,%.1f | LineTo %.1f,%.1f' ):format( markPoints( progress, time )))
	set( 'row' .. index, 'shape5',
		( 'Path mark | StrokeWidth 2 | Stroke Color %s | Fill Color 0,0,0,0'
			.. ' | StrokeStartCap Round | StrokeEndCap Round | StrokeLineJoin Round' ):format(
			color( ink, strength )
		))

	local right = BUTTON_X.expand

	if over > 0 then
		right = done and BUTTON_X.cancel or BUTTON_X.pause

	elseif settled then
		right = CHECK_X - 9
	end

	set( 'name' .. index, 'hidden', 0 )
	set( 'name' .. index, 'y', math.floor( top + lerp( 19, ROW_H / 2, lift ) + 0.5 ))
	set( 'name' .. index, 'w', right - 6 - NAME_X )
	set( 'name' .. index, 'text', clean( item.name ))
	set( 'name' .. index, 'fontColor', color( TEXT, alpha ))

	set( 'info' .. index, 'hidden', settled and 1 or 0 )

	if not settled then
		set( 'info' .. index, 'y', top + 39 )
		set( 'info' .. index, 'w', right - 6 - NAME_X )
		set( 'info' .. index, 'text', infoText( item ))
		set( 'info' .. index, 'fontColor', color( failed and DANGER or MUTED, alpha * ( 1 - quit )))
	end

	-- after the finish every button comes with the pointer
	local fixed = settled and over or 1 - quit
	local pointed = settled and over or over * ( 1 - quit )
	local open = opened[ item.key ]

	drawButton( 'pause', index, top, ( done or failed ) and 0 or alpha * pointed,
		paused and ICON.play or ICON.pause )
	drawButton( 'cancel', index, top, alpha * pointed )
	drawButton( 'expand', index, top, alpha * fixed, open and ICON.shrink or ICON.expand )

	local more = alpha * fixed

	set( 'menu' .. index, 'hidden', more <= 0 and 1 or 0 )

	if more > 0 then
		local dot = color( MUTED, more )

		set( 'menu' .. index, 'y', top + ROW_H / 2 - 12 )
		set( 'menu' .. index, 'shape', 'Rectangle 0,0,20,24 | Fill Color 0,0,0,1 | StrokeWidth 0' )

		for position, y in ipairs({ 6, 12, 18 }) do
			set( 'menu' .. index, 'shape' .. ( position + 1 ),
				( 'Ellipse 10,%d,1.6 | Fill Color %s | StrokeWidth 0' ):format( y, dot ))
		end
	end
end


-- details of the open cards on screen, from a shared set of meters
local function drawDetails( cards, view )
	local used = 0

	for _, card in ipairs( cards ) do
		local open = card.alpha * clamp( opening[ card.item.key ] or 0 )
		local lines = open > 0 and detailLines( card.item ) or {}

		for position, line in ipairs( lines ) do
			local y = card.y + ROW_H + 4 + ( position - 1 ) * DETAIL_H + DETAIL_H / 2 - 4

			-- inside its card and inside the list
			if position * DETAIL_H + 4 <= card.extra and used < DETAILS
				and y + DETAIL_H / 2 > 0 and y - DETAIL_H / 2 < view then

				used = used + 1

				set( 'label' .. used, 'hidden', 0 )
				set( 'label' .. used, 'y', y )
				set( 'label' .. used, 'text', line.label )
				set( 'label' .. used, 'fontColor', color( MUTED, open ))

				set( 'value' .. used, 'hidden', 0 )
				set( 'value' .. used, 'y', y )
				set( 'value' .. used, 'text', clean( line.value ))
				set( 'value' .. used, 'fontColor', color( TEXT, open ))
			end
		end
	end

	for position = used + 1, DETAILS do
		set( 'label' .. position, 'hidden', 1 )
		set( 'value' .. position, 'hidden', 1 )
	end
end


-- ask qBittorrent for the files of a torrent, aria2 sends them with the download
local function fetchFiles( item )
	if item.source == 'aria2' or asking[ item.key ] then
		return
	end

	asking[ item.key ] = true

	qbit:entries( item, function( list )
		asking[ item.key ] = nil
		-- `false` is a list that could not be read
		fetched[ item.key ] = list or fetched[ item.key ] or false
		tips.refresh()
	end )
end


-- tooltip of a download: its whole name and its files
local function filesTip( item )
	local list = fetched[ item.key ]

	if item.source == 'aria2' then
		list = item.entries

	elseif list == nil then
		fetchFiles( item )
	end

	local title = tips.escape( clean( item.name ))

	if list == false then
		return 'Could not read the files', title

	elseif not list then
		return 'Loading files...', title

	elseif #list == 0 then
		return 'No files yet', title
	end

	local lines = { '|:--|--:|' }

	for index = 1, math.min( FILES, #list ) do
		lines[ #lines + 1 ] = '| ' .. tips.escape( clean( list[ index ].name ))
			.. ' | ' .. percentText( list[ index ].progress ) .. ' |'
	end

	if #list > FILES then
		lines[ #lines + 1 ] = '| + ' .. ( #list - FILES ) .. ' more |  |'
	end

	return table.concat( lines, '\n' ), title
end


local function drawBanner( top, alpha )
	local hidden = alpha <= 0 and 1 or 0
	local off = sources.aria.state == 'off'

	set( 'banner', 'hidden', hidden )
	set( 'bannerText', 'hidden', hidden )
	set( 'bannerButton', 'hidden', off and hidden or 1 )
	set( 'bannerButtonText', 'hidden', off and hidden or 1 )

	if hidden == 1 then
		return
	end

	set( 'banner', 'y', top )
	set( 'banner', 'shape',
		( 'Rectangle %d,0,%d,%d,6 | Fill Color %s | StrokeWidth 0' ):format(
			PAD, CARD_W, BANNER_H - GAP, color( WARN .. ',30', alpha )
		))

	set( 'bannerText', 'y', top + ( BANNER_H - GAP ) / 2 )
	set( 'bannerText', 'text', off and 'aria2 is off' or 'aria2 refused the password' )
	set( 'bannerText', 'fontColor', color( WARN, alpha ))

	set( 'bannerButton', 'y', top + 6 )
	set( 'bannerButton', 'shape',
		( 'Rectangle 0,0,70,22,11 | Fill Color %s | StrokeWidth 0' ):format( color( ACCENT, alpha )))
	set( 'bannerButtonText', 'y', top + 17 )
	set( 'bannerButtonText', 'fontColor', color( '255,255,255', alpha ))
end


local function subtitle()
	if notice then
		return notice
	end

	if sources.aria.state == 'loading' and sources.qbit.state == 'loading' then
		return 'Loading...'
	end

	local active = 0

	for _, item in ipairs( items ) do
		if item.status ~= 'done' and item.status ~= 'error' then
			active = active + 1
		end
	end

	local text = active == 0 and 'Nothing in progress'
		or active == 1 and '1 download in progress'
		or active .. ' downloads in progress'

	if sources.qbit.state == 'login' then
		text = text .. '  ·  qBittorrent needs a login'
	end

	return text
end


--- Draw the whole skin from the current state.
function layout()
	local list, full = content()
	local open, part = phase( #list )
	local body = math.floor(( full + PAD ) * open + 0.5 )

	local banner = list[1] and list[1].kind == 'banner'
	local listTop = banner and BANNER_H or 0
	local view = #items == 0 and EMPTY_H or viewHeight()
	local window = math.min( view, body - listTop )

	set( 'subtitle', 'text', clean( subtitle()))
	set( 'toggleGlyph', 'text', expanded and ICON.up or ICON.down )
	set( 'background', 'shape',
		( 'Rectangle 0,0,%d,%d,8 | Fill Color %s | StrokeWidth 0' ):format( WIDTH, HEADER + body, BACK ))
	set( 'list', 'hidden', window < 1 and 1 or 0 )
	set( 'list', 'y', HEADER + listTop )
	set( 'list', 'shape',
		( 'Rectangle 0,0,%d,%d | Fill Color 0,0,0,255 | StrokeWidth 0' ):format( WIDTH, math.max( window, 1 )))

	local empty = false
	local cards, used = {}, {}
	slots = {}

	for position, entry in ipairs( list ) do
		local alpha, offset = part( position )

		if body < 1 then
			alpha = 0
		end

		if entry.kind == 'banner' then
			-- above the list, so the cards scroll below it
			drawBanner( HEADER + offset, alpha )

		elseif entry.kind == 'empty' then
			empty = alpha > 0
			set( 'empty', 'y', offset + EMPTY_H / 2 )
			set( 'empty', 'text', sources.aria.state == 'loading' and 'Loading...' or 'No downloads. Use + to add one.' )
			set( 'empty', 'fontColor', color( MUTED, alpha ))

		else
			local item = items[ entry.index ]
			local y = math.floor( entry.y + offset + 0.5 )
			-- a download keeps its meters while the list scrolls
			local slot = ( entry.index - 1 ) % SLOTS + 1

			used[ slot ] = true
			slots[ slot ] = item
			drawRow( slot, item, y, alpha, ROW_H + entry.extra )

			if entry.extra > 0 then
				cards[ #cards + 1 ] = { item = item, y = y, alpha = alpha, extra = entry.extra }
			end
		end
	end

	if not banner then
		drawBanner( 0, 0 )
	end

	set( 'empty', 'hidden', empty and 0 or 1 )

	for index = 1, SLOTS do
		if not used[ index ] then
			hideRow( index )
		end
	end

	drawDetails( cards, view )

	local most = maxScroll()
	local scrolls = most > 0 and open == 1 and not moving
	set( 'scrollbar', 'hidden', scrolls and 0 or 1 )

	if scrolls then
		local thumb = view * view / ( view + most )

		set( 'scrollbar', 'shape',
			( 'Rectangle 0,%.1f,3,%.1f,1.5 | Fill Color 255,255,255,90 | StrokeWidth 0' ):format(
				( view - thumb ) * math.min( scrolled, most ) / most, thumb
			))
	end
end

local function render()
	layout()
	-- while the card moves the animation redraws each frame
	flush( not moving )
end


-- show a message in the header for a while
local function warn( text )
	notice = text
	noticeTimer:restart()
	render()
end


-- the bars slide to the new progress and a download that has just finished
-- plays its animation
local function animateItems()
	local changed = false

	for _, item in ipairs( items ) do
		local key, progress = item.key, clamp( item.progress )

		if not shown[ key ] then
			shown[ key ], goal[ key ] = progress, progress

		elseif goal[ key ] ~= progress then
			goal[ key ] = progress
			changed = true
		end

		if item.status ~= 'done' then
			stopTween( 'finish:' .. key )
			finishing[ key ] = nil

		elseif not finishing[ key ] then
			if seen[ key ] and expanded then
				finishing[ key ] = 0

				tween( 'finish:' .. key, FINISH, 0, FINISH, function( value )
					finishing[ key ] = value
				end, 'linear' )

			else
				finishing[ key ] = FINISH
			end
		end

		seen[ key ] = true
	end

	if not changed then
		return
	end

	if not expanded then
		for key, progress in pairs( goal ) do
			shown[ key ] = progress
		end

		return
	end

	for key, progress in pairs( shown ) do
		start[ key ] = progress
	end

	tween( 'bars', 300, 0, 1, function( value )
		for key, progress in pairs( start ) do
			shown[ key ] = lerp( progress, goal[ key ], value )
		end
	end )
end


-- put the downloads of the sources together, newest first
local function merge()
	items = {}

	for _, name in ipairs({ 'aria', 'qbit' }) do
		for _, item in ipairs( sources[ name ].items ) do
			if not removed[ item.key ] then
				if not order[ item.key ] then
					sequence = sequence + 1
					order[ item.key ] = sequence
				end

				items[ #items + 1 ] = item
			end
		end
	end

	table.sort( items, function( a, b )
		return order[ a.key ] > order[ b.key ]
	end )

	-- the list may have become shorter
	local most = maxScroll( true )

	if scrollGoal > most then
		stopTween( 'scroll' )
		scrollGoal = most
		scrolled = math.min( scrolled, most )
	end

	animateItems()
	render()
	tips.refresh()
end


local function poll()
	for _, source in pairs( sources ) do
		if not source.busy then
			source.busy = true

			source.client:list( function( state, list )
				source.busy  = false
				source.state = state
				source.items = list

				if source.client == aria and state == 'on' and notice == STARTING then
					notice = nil
				end

				merge()
			end )
		end
	end

	-- the files on the tooltip of a torrent follow its progress
	local index = tonumber(( tips.owner() or '' ):match( '^name(%d+)$' ))

	if index and slots[ index ] then
		fetchFiles( slots[ index ])
	end
end


local function toggle()
	if moving then
		return
	end

	local count = #content()
	local total = duration( not expanded, count )

	expanded = not expanded
	moving = expanded and 'open' or 'close'
	clock = 0

	local target = {}

	function target:time( value )
		clock = tonumber( value )
	end

	function target:update()
		layout()
		flush( false )
	end

	animate( target, total )
		:keyframes({ from = { time = 0 }, to = { time = total }})
		:onfinish( function()
			moving = nil
			render()
			rain:bang( 'redraw' )
		end )
		:play()
end


local function scrollTo( value )
	scrollGoal = value

	tween( 'scroll', 200, math.min( scrolled, maxScroll()), value, function( pixels )
		scrolled = pixels
	end )
end


local function wheel( _, event )
	if not expanded or moving then
		return
	end

	local most = maxScroll( true )
	local from = math.min( scrollGoal, most )
	local step = event.type == 'wheeldown' and ROW_H + GAP or -( ROW_H + GAP )
	local value = math.max( 0, math.min( most, from + step ))

	if value ~= from or value ~= scrolled then
		scrollTo( value )
	end
end


local function setHover( index, value )
	tween( 'hover' .. index, 150, hover[ index ] or 0, value, function( alpha )
		hover[ index ] = alpha
	end )
end


local function slideDetails( key, value )
	tween( 'open:' .. key, 200, opening[ key ] or 0, value, function( factor )
		opening[ key ] = factor
	end )
end


-- scroll that brings an opening card into view, starting from `from`
local function reveal( item, from )
	local top = 0

	for _, other in ipairs( items ) do
		if other.key == item.key then
			break
		end

		top = top + ROW_H + extraOf( other, true ) + GAP
	end

	local height = ROW_H + extraOf( item, true )
	local view = viewHeight()

	if height <= view then
		return math.max( math.min( from, top ), top + height - view )
	end

	-- the card does not fit, its details come first
	return math.min( top + ROW_H, top + height - view )
end


-- show or hide the details of a download, any number of cards may be open
local function toggleDetails( item )
	if not item then
		return
	end

	local key = item.key

	opened[ key ] = not opened[ key ] or nil
	slideDetails( key, opened[ key ] and 1 or 0 )

	local value = math.min( scrollGoal, maxScroll( true ))

	if opened[ key ] then
		value = reveal( item, value )
	end

	scrollTo( value )
	render()
end

local function togglePause( item )
	if not item or item.status == 'done' or item.status == 'error' then
		return
	end

	local client = item.source == 'aria2' and aria or qbit
	local action = item.status == 'paused' and client.resume or client.pause

	action( client, item, function( result, message )
		if not result then
			warn( message )
		end

		poll()
	end )
end


-- the files may still be open for a moment after the download is removed
local function recycleLater( paths, root )
	timer.after( 1500, function()
		if not recycle( paths, root ) then
			warn( 'Some files stayed on disk' )
		end
	end ):play()
end


local function cancel( item )
	if not item then
		return
	end

	if msgbox( 'Remove this download?\n\n' .. item.name, TITLE ) ~= YES then
		return
	end

	local erase = msgbox( 'Move its files to the recycle bin?\n\nNo keeps them on disk.', TITLE ) == YES

	local function remove( client, done )
		removed[ item.key ] = true
		merge()

		client:remove( item, function( result, message )
			if not result then
				removed[ item.key ] = nil
				warn( message == 'off' and 'The download program is off' or message )

			elseif done then
				done()
			end

			poll()
		end )
	end

	if item.source == 'aria2' then
		remove( aria, erase and function()
			local paths = {}

			for _, path in ipairs( item.files ) do
				paths[ #paths + 1 ] = path
				-- control file of an incomplete download
				paths[ #paths + 1 ] = path .. '.aria2'
			end

			if item.torrent then
				paths[ #paths + 1 ] = item.dir .. '/' .. item.torrent .. '.aria2'
			end

			recycleLater( paths, item.dir )
		end )

	elseif erase then
		-- the list of files is gone once the torrent is removed
		qbit:files( item, function( paths, root )
			if not paths then
				return warn( 'Could not read the files, nothing was removed' )
			end

			remove( qbit, function()
				recycleLater( paths, root )
			end )
		end )

	else
		remove( qbit )
	end
end


local function windows()
	local winapi = import( 'winapi' )
	winapi.set_encoding( winapi.CP_UTF8 )

	return winapi
end


local function openFolder( item )
	local path = ( item.folder or '' ):gsub( '/', '\\' )

	if path == '' or not windows().shell_exec( 'open', path ) then
		warn( 'Could not open the folder' )
	end
end


local function showMenu( item )
	if not item then
		return
	end

	local menu = popupmenu( rain.hwnd ):add( 'Open folder', function()
		openFolder( item )
	end )

	if item.link then
		menu:add( 'Copy link', function()
			windows().set_clipboard( item.link )
			warn( 'Link copied' )
		end )
	end

	menu:show()
end


local function added( result, message )
	if not result then
		warn( message == 'off' and 'Turn aria2 on first' or message )
	end

	poll()
end


local function clipboard()
	return windows().get_clipboard() or ''
end


local function pasteLink()
	local count = 0

	for line in clipboard():gmatch( '[^\r\n]+' ) do
		line = line:match( '^%s*(.-)%s*$' )

		local lower = line:lower()

		if lower:match( '^magnet:%?' ) or lower:match( '^https?://' ) or lower:match( '^s?ftp://' ) then
			count = count + 1
			aria:addLink( line, folder, added )
		end
	end

	if count == 0 then
		warn( 'The clipboard has no link' )
	end
end


local function openFile()
	local path = Aria2.chooseFile()

	if path then
		aria:addFile( path, folder, added )
	end
end


local function addMenu()
	popupmenu( rain.hwnd )
		:add( 'Paste link', pasteLink )
		:add( 'Open .torrent / .metalink...', openFile )
		:show()
end


local function openSettings()
	rain:bang( 'activateConfig', rain:var( 'CURRENTCONFIG' ) .. '\\Settings', 'skin.ini' )
end


--- Read the saved settings again. Global, the settings skin calls it.
function reload()
	folder = dp:get( 'folder', rain:absPath( 'downloads' ))

	local previous = qbit
	qbit = createQbit()
	-- torrents already on screen stay after they finish
	qbit.watched = previous.watched

	sources.qbit.client = qbit
	sources.qbit.busy   = false
	poll()
end


local function turnOn()
	lfs.rmkdir( folder )
	lfs.rmkdir( data )

	local started = aria:start(
		rain:absPath( '#@#assets\\aria2\\aria2c.exe' ),
		rain:absPath( 'aria2.conf' ),
		folder,
		data
	)

	if not started then
		return warn( 'Could not run aria2c.exe' )
	end

	warn( STARTING )

	timer.after( 5000, function()
		if sources.aria.state ~= 'on' then
			warn( 'aria2 did not start, see data\\aria2.log' )
		end
	end ):play()
end


function rain:init()
	if dp:get( 'glass', true ) then
		glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })
	end

	noticeTimer = timer.after( 5000, function()
		notice = nil
		render()
	end )

	tips.bind( 'settingsButton', 'Settings', openSettings )
	tips.bind( 'addButton', 'Add a download', addMenu )
	tips.bind( 'toggleButton', function()
		return expanded and 'Collapse' or 'Expand'
	end, toggle )
	tips.bind( 'closeButton', 'Close', function()
		rain:bang( 'deactivateConfig' )
	end )
	meter( 'bannerButton' ):event( 'leftup', turnOn ):update()
	-- the background covers the whole skin, no other meter takes the wheel
	meter( 'background' ):event( 'wheelup wheeldown', wheel ):update()

	local buttons = {
		pause = { togglePause, function( item )
			return item.status == 'paused' and 'Resume' or 'Pause'
		end },

		cancel = { cancel, function( item )
			return item.status == 'done' and 'Remove' or 'Cancel'
		end },

		expand = { toggleDetails, function( item )
			return opened[ item.key ] and 'Hide details' or 'Show details'
		end },

		menu = { showMenu, function()
			return 'More'
		end }
	}

	for index = 1, SLOTS do
		meter( 'row' .. index )
			:event( 'over', function() setHover( index, 1 ) end )
			:event( 'leave', function() setHover( index, 0 ) end )
			:update()

		for name, button in pairs( buttons ) do
			local action, label = button[1], button[2]

			tips.bind( name .. index, function()
				return slots[ index ] and label( slots[ index ])
			end, function()
				action( slots[ index ])
			end )
		end

		tips.bind( 'name' .. index, function()
			if slots[ index ] then
				return filesTip( slots[ index ])
			end
		end )
	end

	render()
	poll()
	timer.every( 1000, poll ):play()
end
