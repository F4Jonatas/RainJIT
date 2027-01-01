--- Settings of the Downloader skin: the qBittorrent login, the folder of the
-- downloads and aria2. What is saved here is applied to the Downloader at once.
--
-- @author F4Jonatas
-- @license GPL v2.0 License

-- the sources of the downloads belong to the Downloader
package.path = rain:absPath( '..\\lua' ) .. '\\?.lua;' .. package.path

local utf8   = require( 'string.utf8' )
local depot  = require( 'depot' )
local meter  = require( 'meter' )
local glass  = require( 'glass' )
local timer  = require( 'timer' )
local lfs    = require( 'lfs' )
local hotkey = require( 'hotkey' )
local Aria2  = require( 'aria2' )
local Qbit   = require( 'qBittorrent' )
local tips   = require( 'tips' )


local ACCENT = rain:var( 'ACCENT' )
local MUTED  = rain:var( 'MUTED' )
local DANGER = rain:var( 'DANGER' )
local WARN   = rain:var( 'WARN' )
local FIELD  = rain:var( 'FIELD' )

local DOT       = utf8.char( 0x25CF )
local ICON_SHOW = utf8.char( 0xE7B3 )
local ICON_HIDE = utf8.char( 0xED1A )

local ORDER = { 'user', 'password', 'port' }

local STATUS = {
	on      = { 'Connected', ACCENT },
	open    = { 'Connected, no login asked', ACCENT },
	login   = { 'Needs a login', WARN },
	off     = { 'Not running', MUTED },
	banned  = { 'Blocked', DANGER },
	refused = { 'Wrong password', DANGER }
}


local dp = depot{ skin = 'Downloader' }

local token = dp:get( 'rpc-secret' )

if not token then
	token = Aria2.secret()
	dp:set( 'rpc-secret', token )
end

local aria   = Aria2( token )
local folder = dp:get( 'folder', rain:absPath( '..\\downloads' ))

-- `size` is the number of characters that fit in the field
local fields = {
	user     = { value = dp:get( 'qbit-user', '', true ), size = 30 },
	password = { value = dp:get( 'qbit-password', '', true ), size = 20 },
	port     = { value = tostring( dp:get( 'qbit-port', 8081 )), size = 5 }
}

-- field being typed, blink of its cursor
local focused, cursor, visible
local busy, showPassword = false, false
local ariaState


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


local function flush()
	if not next( dirty ) then
		return
	end

	for name in pairs( dirty ) do
		rain:bang( 'updateMeter', name )
	end

	dirty = {}
	rain:bang( 'redraw' )
end


-- quotes and line breaks would break the bang
local function clean( text )
	return ( tostring( text ):gsub( '"', "'" ):gsub( '[\r\n\t]+', ' ' ))
end


local function characters( text )
	local list = {}

	for character in text:gmatch( '[%z\1-\127\194-\244][\128-\191]*' ) do
		list[ #list + 1 ] = character
	end

	return list
end


local function drawField( name )
	local field = fields[ name ]
	local list = characters( field.value )

	if name == 'password' and not showPassword then
		for index = 1, #list do
			list[ index ] = DOT
		end
	end

	-- while typing the end of a long text is the part on screen
	local first = focused == name and math.max( 1, #list - field.size + 1 ) or 1
	local text = table.concat( list, '', first )

	if focused == name and visible then
		text = text .. '|'
	end

	set( name .. 'Text', 'text', clean( text ))
	set( name .. 'Field', 'shape',
		( 'Rectangle 0.5,0.5,%d,29,5 | Fill Color %s | StrokeWidth 1 | Stroke Color %s' ):format(
			name == 'port' and 89 or 251, FIELD, focused == name and ACCENT or '0,0,0,0'
		))
end


local function drawFields()
	for _, name in ipairs( ORDER ) do
		drawField( name )
	end

	flush()
end


local function status( state )
	local entry = STATUS[ state ]

	set( 'qbitStatus', 'text', DOT .. ' ' .. entry[1] )
	set( 'qbitStatus', 'fontColor', entry[2] )
end


local function message( text, color )
	set( 'message', 'text', clean( text ))
	set( 'message', 'fontColor', color or MUTED )
	flush()
end


local function drawFolder()
	set( 'folderText', 'text', clean( folder ))
	flush()
end


-- the Downloader reads the depot again
local function apply()
	rain:bang( 'commandMeasure', 'lua', 'reload()', rain:var( 'ROOTCONFIG' ) .. '\\Downloader' )
end


local function focus( name )
	focused = name
	visible = true
	cursor:restart()
	drawFields()
end


--- Leave the field being typed. Global for `OnUnfocusAction`.
function blur()
	if not focused then
		return
	end

	focused = nil
	cursor:cancel()
	drawFields()
end


local function port()
	local value = tonumber( fields.port.value )

	if value and value >= 1 and value <= 65535 then
		return value
	end
end


local function testDone( state, version, used )
	busy = false
	set( 'testText', 'text', 'Test and save' )
	status( state )

	if state == 'on' then
		dp:set( 'qbit-port', used.port )
		dp:set( 'qbit-user', used.user )
		dp:set( 'qbit-password', used.password )
		dp:set( 'qbit-verified', true )
		apply()
		message( 'Saved. Connected to qBittorrent ' .. version, ACCENT )

	elseif state == 'open' then
		dp:set( 'qbit-port', used.port )
		apply()
		message( 'Port saved. qBittorrent asks no login from this PC, so the user and the password were not checked.', ACCENT )

	elseif state == 'login' then
		message( 'Type the user and the password. Nothing was saved.', WARN )

	elseif state == 'off' then
		message( 'No qBittorrent answered on port ' .. used.port .. '. Is it open, with the Web UI on?', WARN )

	elseif state == 'banned' then
		message( 'qBittorrent blocked this PC after too many wrong logins. Restart qBittorrent and try again.', DANGER )

	else
		message( 'Refused. Sent the user "' .. used.user .. '". Nothing was saved.', DANGER )
	end
end


local function testAndSave()
	if busy then
		return
	end

	local used = {
		port     = port(),
		user     = fields.user.value:match( '^%s*(.-)%s*$' ),
		password = fields.password.value
	}

	if not used.port then
		return message( 'Type a port from 1 to 65535', DANGER )
	end

	busy = true
	set( 'testText', 'text', 'Testing...' )
	message( '' )

	Qbit( used ):test( function( state, version )
		testDone( state, version, used )
	end )
end


-- state of the saved login, only an accepted one is sent
local function checkQbit()
	local verified = dp:get( 'qbit-verified' )

	Qbit({
		port      = dp:get( 'qbit-port', 8081 ),
		user      = verified and fields.user.value or nil,
		password  = verified and fields.password.value or nil,
		onRefused = function()
			dp:set( 'qbit-verified', false )
		end

	}):test( function( state )
		-- a test asked meanwhile is newer
		if not busy then
			status( state )
			flush()
		end
	end )
end


local function drawAria()
	local text, color = 'Off', MUTED

	if ariaState == 'on' then
		text, color = 'On', ACCENT

	elseif ariaState == 'refused' then
		text, color = 'Another aria2 is using the port', DANGER

	elseif ariaState == 'starting' then
		text = 'Starting...'

	elseif ariaState == 'failed' then
		text, color = 'Did not start, see data\\aria2.log', DANGER
	end

	local off = ariaState == 'off' or ariaState == 'failed'

	set( 'ariaStatus', 'text', DOT .. ' ' .. text )
	set( 'ariaStatus', 'fontColor', color )
	set( 'turnButton', 'hidden', off and 0 or 1 )
	set( 'turnText', 'hidden', off and 0 or 1 )
	flush()
end


local function checkAria()
	aria:list( function( state )
		-- `starting` and `failed` stay until aria2 answers
		if state == 'off' and ( ariaState == 'starting' or ariaState == 'failed' ) then
			return
		end

		ariaState = state
		drawAria()
	end )
end


local function turnOn()
	if ariaState ~= 'off' and ariaState ~= 'failed' then
		return
	end

	local data = rain:absPath( '..\\data' ):gsub( '[\\/]+$', '' ) .. '\\'

	lfs.rmkdir( folder )
	lfs.rmkdir( data )

	local started = aria:start(
		rain:absPath( '#@#assets\\aria2\\aria2c.exe' ),
		rain:absPath( '..\\aria2.conf' ),
		folder,
		data
	)

	ariaState = started and 'starting' or 'failed'
	drawAria()

	if started then
		timer.after( 5000, function()
			if ariaState == 'starting' then
				ariaState = 'failed'
				drawAria()
			end
		end ):play()
	end
end


local function chooseFolder()
	blur()

	local path = lfs.selectFolder( 'Where new downloads will be saved' )

	if path then
		folder = path
		dp:set( 'folder', folder )
		drawFolder()
		apply()
	end
end


local function toggleEye()
	showPassword = not showPassword

	set( 'eyeGlyph', 'text', showPassword and ICON_HIDE or ICON_SHOW )
	drawFields()
end


local function paste()
	local winapi = import( 'winapi' )
	winapi.set_encoding( winapi.CP_UTF8 )

	return (( winapi.get_clipboard() or '' ):gsub( '[\r\n\t]', '' ))
end


local function typed( text )
	local field = fields[ focused ]

	if focused == 'port' then
		text = text:gsub( '%D', '' )
		field.value = ( field.value .. text ):sub( 1, 5 )
	else
		field.value = field.value .. text
	end
end


local function onKey( event )
	if not focused then
		return
	end

	local field = fields[ focused ]
	-- AltGr comes as Ctrl with Alt
	local shortcut = event.ctrl and not event.alt
	local byte = event.char:byte()

	if event.code == 13 then
		blur()
		return testAndSave()

	elseif event.code == 27 then
		return blur()

	elseif event.code == 9 then
		for index, name in ipairs( ORDER ) do
			if name == focused then
				local step = event.shift and -1 or 1
				return focus( ORDER[ ( index - 1 + step ) % #ORDER + 1 ])
			end
		end

	elseif event.code == 8 then
		field.value = shortcut and '' or string.utf8_remove_last( field.value )

	elseif shortcut and event.vk == 'VK_V' then
		typed( paste())

	elseif not shortcut and byte and byte >= 32 and byte ~= 127 then
		typed( event.char )

	else
		return
	end

	visible = true
	cursor:restart()
	drawFields()
end


function rain:init()
	if dp:get( 'glass', true ) then
		glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })
	end

	cursor = timer.every( 500, function()
		visible = not visible
		drawField( focused )
		flush()
	end )

	-- only while this window has the focus
	hotkey.keyboard({
		vk       = 'all',
		on       = 'press',
		focus    = true,
		callback = onKey
	})

	for _, name in ipairs( ORDER ) do
		meter( name .. 'Field' ):event( 'leftup', function()
			focus( name )
		end ):update()
	end

	meter( 'background' ):event( 'leftup', blur ):update()
	tips.bind( 'eyeButton', function()
		return showPassword and 'Hide password' or 'Show password'
	end, toggleEye )
	-- the whole path, a long one does not fit
	tips.bind( 'folderText', function()
		return tips.escape( clean( folder ))
	end )
	meter( 'testButton' ):event( 'leftup', function()
		blur()
		testAndSave()
	end ):update()
	meter( 'chooseButton' ):event( 'leftup', chooseFolder ):update()
	meter( 'turnButton' ):event( 'leftup', turnOn ):update()
	tips.bind( 'closeButton', 'Close', function()
		rain:bang( 'deactivateConfig' )
	end )

	drawFields()
	drawFolder()
	checkQbit()
	checkAria()
	timer.every( 2000, checkAria ):play()
end
