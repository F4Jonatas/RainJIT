--- aria2 source of the Downloader skin, through JSON-RPC over HTTP.
-- Also starts `aria2c.exe` and picks a `.torrent` or `.metalink` file.
--
-- @module aria2
-- @author F4Jonatas
-- @license GPL v2.0 License

local ffi   = require( 'ffi' )
local bit   = require( 'bit' )
local fetch = require( 'fetch' )
local json  = require( 'json' )
local timer = require( 'timer' )
require( 'string.utf8' )


ffi.cdef[[
	void* _wfopen( const wchar_t* path, const wchar_t* mode );
	size_t fread( void* buffer, size_t size, size_t count, void* stream );
	int fclose( void* stream );

	unsigned char SystemFunction036( void* buffer, unsigned long length );

	typedef struct {
		uint32_t       lStructSize;
		void*          hwndOwner;
		void*          hInstance;
		const wchar_t* lpstrFilter;
		wchar_t*       lpstrCustomFilter;
		uint32_t       nMaxCustFilter;
		uint32_t       nFilterIndex;
		wchar_t*       lpstrFile;
		uint32_t       nMaxFile;
		wchar_t*       lpstrFileTitle;
		uint32_t       nMaxFileTitle;
		const wchar_t* lpstrInitialDir;
		const wchar_t* lpstrTitle;
		uint32_t       Flags;
		uint16_t       nFileOffset;
		uint16_t       nFileExtension;
		const wchar_t* lpstrDefExt;
		intptr_t       lCustData;
		void*          lpfnHook;
		const wchar_t* lpTemplateName;
		void*          pvReserved;
		uint32_t       dwReserved;
		uint32_t       FlagsEx;
	} DOWNLOADER_OPENFILENAMEW;

	int GetOpenFileNameW( DOWNLOADER_OPENFILENAMEW* dialog );
]]


local HOST = 'http://127.0.0.1:6800/jsonrpc'

-- fields asked for each download
local KEYS = {
	'gid', 'status', 'totalLength', 'completedLength', 'downloadSpeed', 'dir',
	'files', 'bittorrent', 'errorMessage', 'followedBy', 'infoHash'
}

local STATUS = {
	active   = 'downloading',
	waiting  = 'queued',
	paused   = 'paused',
	complete = 'done',
	error    = 'error'
}

local BASE64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'


local Aria2 = {}
Aria2.__index = Aria2


local function base64( data )
	local out = {}

	for index = 1, #data, 3 do
		local a, b, c = data:byte( index, index + 2 )
		local value = bit.bor( bit.lshift( a, 16 ), bit.lshift( b or 0, 8 ), c or 0 )

		for position = 1, 4 do
			local six = bit.band( bit.rshift( value, 24 - position * 6 ), 63 )
			out[ #out + 1 ] = BASE64:sub( six + 1, six + 1 )
		end

		if not b then
			out[ #out - 1 ], out[ #out ] = '=', '='

		elseif not c then
			out[ #out ] = '='
		end
	end

	return table.concat( out )
end


-- `_wfopen` is not reached through `ffi.C`
local crt = ffi.load( 'msvcrt' )


-- `io.open` does not take UTF-8 paths
local function readFile( path )
	local file = crt._wfopen( string.wcs( path ), string.wcs( 'rb' ))

	if file == nil then
		return nil
	end

	local buffer = ffi.new( 'uint8_t[65536]' )
	local parts  = {}

	while true do
		local size = tonumber( crt.fread( buffer, 1, 65536, file ))

		if size == 0 then
			break
		end

		parts[ #parts + 1 ] = ffi.string( buffer, size )
	end

	crt.fclose( file )
	return table.concat( parts )
end


-- create an empty file, keeping the content of an existing one
local function touch( path )
	local file = crt._wfopen( string.wcs( path ), string.wcs( 'ab' ))

	if file ~= nil then
		crt.fclose( file )
	end
end


local function baseName( path )
	return path:match( '([^\\/]+)[\\/]*$' ) or path
end


-- turn one task of aria2 into an item of the list
local function toItem( task )
	local total = tonumber( task.totalLength ) or 0
	local done  = tonumber( task.completedLength ) or 0
	local speed = tonumber( task.downloadSpeed ) or 0
	local paths, entries = {}, {}
	local name, metadata

	local info = task.bittorrent and task.bittorrent.info
	local torrent = info and info.name

	for _, file in ipairs( task.files or {} ) do
		local path = file.path or ''

		if path:find( '^%[METADATA%]' ) then
			metadata = true
			name = 'Magnet ' .. path:sub( 11 )

		elseif path ~= '' then
			paths[ #paths + 1 ] = path

			local length = tonumber( file.length ) or 0

			if file.selected ~= 'false' then
				entries[ #entries + 1 ] = {
					name     = baseName( path ),
					progress = length > 0 and ( tonumber( file.completedLength ) or 0 ) / length or 0
				}
			end
		end
	end

	if torrent then
		name = torrent
	end

	local file = task.files and task.files[1]
	local uri  = file and file.uris and file.uris[1]

	if not name then
		name = paths[1] and baseName( paths[1] )
			or uri and baseName(( uri.uri:gsub( '[?#].*$', '' )))
			or task.gid
	end

	-- a torrent is linked by its hash, the others by their address
	local link = task.infoHash and 'magnet:?xt=urn:btih:' .. task.infoHash
		or uri and uri.uri

	return {
		key      = 'aria2:' .. task.gid,
		source   = 'aria2',
		id       = task.gid,
		name     = name,
		status   = STATUS[ task.status ] or task.status,
		progress = total > 0 and done / total or 0,
		size     = total,
		speed    = speed,
		eta      = speed > 0 and ( total - done ) / speed or nil,
		error    = task.errorMessage,
		metadata = metadata,
		files    = paths,
		torrent  = torrent,
		dir      = task.dir,
		folder   = task.dir,
		entries  = entries,
		link     = link
	}
end


--- Random password for the RPC of aria2.
--
-- @return (string) 32 hex digits
function Aria2.secret()
	local advapi32 = ffi.load( 'advapi32' )
	local bytes = ffi.new( 'uint8_t[16]' )
	assert( advapi32.SystemFunction036( bytes, 16 ) ~= 0, 'no random bytes' )

	local out = {}

	for index = 0, 15 do
		out[ index + 1 ] = ( '%02x' ):format( bytes[ index ])
	end

	return table.concat( out )
end


--- Send a request, without adding the token.
--
-- @param (string) method
-- @param (table) params
-- @param (function) [callback] `( result, message )`, the message is `'off'`
--   when aria2 does not answer
function Aria2:send( method, params, callback )
	local body = json.encode({
		jsonrpc = '2.0',
		id      = 'downloader',
		method  = method,
		params  = params
	})

	fetch.async( HOST, {
		method  = 'POST',
		headers = { ['Content-Type'] = 'application/json' },
		body    = body,
		timeout = 5000

	}):send( function( _, response )
		if not callback then
			return
		end

		local data = response.status > 0 and response:json() or nil

		if not data then
			callback( nil, 'off' )

		elseif data.error then
			callback( nil, data.error.message )

		else
			callback( data.result )
		end
	end )
end


--- Call a method of aria2 with the token.
--
-- @param (string) method
-- @param (table) params Values after the token
-- @param (function) [callback] See `send`
function Aria2:call( method, params, callback )
	local list = { 'token:' .. self.token }

	for index = 1, #params do
		list[ #list + 1 ] = params[ index ]
	end

	self:send( method, list, callback )
end


--- Read every download of aria2.
--
-- @param (function) callback `( state, items )`, the state is `'on'`, `'off'`
--   or `'refused'` when the password is wrong
function Aria2:list( callback )
	local token = 'token:' .. self.token

	local calls = {
		{ methodName = 'aria2.tellActive',  params = { token, KEYS }},
		{ methodName = 'aria2.tellWaiting', params = { token, 0, 100, KEYS }},
		{ methodName = 'aria2.tellStopped', params = { token, 0, 100, KEYS }}
	}

	self:send( 'system.multicall', { calls }, function( result, message )
		if not result then
			return callback( message == 'off' and 'off' or 'refused', {} )
		end

		local items = {}

		for _, answer in ipairs( result ) do
			-- an error comes as an object instead of a list in a list
			if answer.message then
				return callback( 'refused', {} )
			end

			for _, task in ipairs( answer[1] ) do
				-- a finished magnet is followed by the download of its files
				if task.status ~= 'removed' and not ( task.status == 'complete' and task.followedBy ) then
					items[ #items + 1 ] = toItem( task )
				end
			end
		end

		callback( 'on', items )
	end )
end


--- Start `aria2c.exe` without a window. It keeps running when the skin closes.
--
-- @param (string) exe Path of `aria2c.exe`
-- @param (string) conf Path of `aria2.conf`
-- @param (string) folder Where the downloads go
-- @param (string) data Folder of the session and the log, ending in `\`
-- @return (boolean)
function Aria2:start( exe, conf, folder, data )
	local winapi = import( 'winapi' )
	winapi.set_encoding( winapi.CP_UTF8 )

	-- aria2 does not start when the input file is missing
	touch( data .. 'session.txt' )

	-- a final backslash would escape the closing quote
	folder = folder:gsub( '[\\/]+$', '' )

	if folder:match( '^%a:$' ) then
		folder = folder .. '\\.'
	end

	local args = {
		'--conf-path="' .. conf .. '"',
		'--dir="' .. folder .. '"',
		'--rpc-secret=' .. self.token,
		'--rpc-listen-all=false',
		'--rpc-allow-origin-all=false',
		'--input-file="' .. data .. 'session.txt"',
		'--save-session="' .. data .. 'session.txt"',
		'--log="' .. data .. 'aria2.log"'
	}

	return winapi.shell_exec( nil, exe, table.concat( args, ' ' ), data, winapi.SW_HIDE )
end


--- Add a URL or a magnet link.
function Aria2:addLink( link, folder, callback )
	self:call( 'aria2.addUri', {{ link }, { dir = folder }}, callback )
end


--- Add a `.torrent` or a `.metalink` file.
function Aria2:addFile( path, folder, callback )
	local content = readFile( path )

	if not content or content == '' then
		return callback( nil, 'Could not read the file' )
	end

	if path:lower():match( '%.torrent$' ) then
		self:call( 'aria2.addTorrent', { base64( content ), json.array(), { dir = folder }}, callback )

	else
		self:call( 'aria2.addMetalink', { base64( content ), { dir = folder }}, callback )
	end
end


function Aria2:pause( item, callback )
	self:call( 'aria2.forcePause', { item.id }, callback )
end


function Aria2:resume( item, callback )
	self:call( 'aria2.unpause', { item.id }, callback )
end


--- Take a download out of the list. The files stay on disk.
--
-- @param (table) item
-- @param (function) callback `( result, message )`
function Aria2:remove( item, callback )
	if item.status == 'done' or item.status == 'error' then
		return self:call( 'aria2.removeDownloadResult', { item.id }, callback )
	end

	self:call( 'aria2.forceRemove', { item.id }, function( result, message )
		if result then
			-- the result of a removed download only exists after it stops
			timer.after( 1000, function()
				self:call( 'aria2.removeDownloadResult', { item.id })
			end ):play()
		end

		callback( result, message )
	end )
end


--- Native dialog to choose a `.torrent` or a `.metalink` file.
--
-- @return (string|nil) Path of the file
function Aria2.chooseFile()
	local comdlg32 = ffi.load( 'comdlg32' )

	-- pairs of text separated by `\0`, ending with two of them
	local parts  = { 'Torrent and Metalink', '*.torrent;*.metalink;*.meta4' }
	local filter = ffi.new( 'wchar_t[256]' )
	local length = 0

	for _, part in ipairs( parts ) do
		local wide = string.wcs( part )
		local size = ffi.sizeof( wide ) / 2

		ffi.copy( filter + length, wide, size * 2 )
		length = length + size
	end

	local path   = ffi.new( 'wchar_t[1024]' )
	local dialog = ffi.new( 'DOWNLOADER_OPENFILENAMEW' )

	dialog.lStructSize = ffi.sizeof( dialog )
	dialog.hwndOwner   = rain.hwnd
	dialog.lpstrFilter = filter
	dialog.lpstrFile   = path
	dialog.nMaxFile    = 1024
	-- explorer style, existing file, hide read only, keep the current folder
	dialog.Flags       = bit.bor( 0x80000, 0x1000, 0x800, 0x4, 0x8 )

	if comdlg32.GetOpenFileNameW( dialog ) == 0 then
		return nil
	end

	return string.mbs( path )
end


--- Create the source: `Aria2( token )`, the token being the password of the RPC.
return setmetatable( Aria2, {
	__call = function( _, token )
		return setmetatable({ token = token }, Aria2 )
	end
})
