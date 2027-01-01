--- qBittorrent source of the Downloader skin, through its Web API.
-- Torrents are read, paused, resumed and removed, never added.
--
-- @module qBittorrent
-- @author F4Jonatas
-- @license GPL v2.0 License

local fetch = require( 'fetch' )


-- `eta` of a torrent without an estimate
local NO_ETA = 8640000

local Qbit = {}
Qbit.__index = Qbit


local function encode( text )
	return ( tostring( text ):gsub( '[^%w%-%._~]', function( char )
		return ( '%%%02X' ):format( char:byte())
	end ))
end


local function statusOf( torrent )
	local state = torrent.state or ''

	if state == 'error' or state == 'missingFiles' then
		return 'error'

	elseif torrent.progress >= 1 then
		return 'done'

	elseif state:find( '^paused' ) or state:find( '^stopped' ) then
		return 'paused'

	elseif state:find( '^queued' ) then
		return 'queued'
	end

	return 'downloading'
end


--- Send a request to the Web API.
--
-- @param (string) path Path below `/api/v2/`
-- @param (string|nil) body Form data, the request is a GET without it
-- @param (function) callback `( response )`
function Qbit:request( path, body, callback )
	local headers = {
		Referer = self.url,
		Cookie  = self.cookie
	}

	if body then
		headers['Content-Type'] = 'application/x-www-form-urlencoded'
	end

	fetch.async( self.url .. '/api/v2/' .. path, {
		method  = body and 'POST' or 'GET',
		headers = headers,
		body    = body,
		timeout = 5000

	}):send( function( _, response )
		callback( response )
	end )
end


--- Send the login.
--
-- @param (function) callback `( ok, reason )`, the reason of a failure is
--   `'off'`, `'banned'` or `'refused'`
function Qbit:authenticate( callback )
	local body = 'username=' .. encode( self.user ) .. '&password=' .. encode( self.password )

	self:request( 'auth/login', body, function( response )
		if response.ok and response:text() ~= 'Fails.' then
			local cookies = response:cookies()
			local named = 'QBT_SID_' .. self.port
			local sid = cookies['SID'] or cookies[ named ]

			if sid then
				self.cookie = 'SID=' .. sid .. ';' .. named .. '=' .. sid
				return callback( true )
			end
		end

		if response.status <= 0 then
			return callback( false, 'off' )
		end

		-- qBittorrent answers 403 to every login of a banned address
		local reason = response.status == 403 and 'banned' or 'refused'

		self.refused = true
		print.warn( '[Downloader] qBittorrent ' .. reason .. ' the user "' .. self.user .. '" (HTTP ' .. response.status .. ')' )

		if reason == 'refused' and self.onRefused then
			self.onRefused()
		end

		callback( false, reason )
	end )
end


--- Check the connection and the login, without changing anything.
--
-- @param (function) callback `( state, version )`, the state is `'on'` (the
--   login was accepted), `'open'` (no login is asked), `'login'` (user or
--   password missing), `'off'`, `'banned'` or `'refused'`
function Qbit:test( callback )
	local function version( first )
		self:request( 'app/version', nil, function( response )
			if response.status <= 0 then
				return callback( 'off' )

			elseif response.ok then
				return callback( first and 'open' or 'on', response:text())

			elseif not first then
				return callback( 'refused' )

			elseif response.status ~= 401 and response.status ~= 403 then
				-- another program answers on the port
				return callback( 'off' )

			elseif ( self.user or '' ) == '' or ( self.password or '' ) == '' then
				return callback( 'login' )
			end

			self:authenticate( function( ok, reason )
				if ok then
					return version( false )
				end

				callback( reason )
			end )
		end )
	end

	self.cookie = nil
	version( true )
end


function Qbit:toItems( torrents )
	local items = {}

	for _, torrent in ipairs( torrents ) do
		local hash = torrent.hash
		local done = torrent.progress >= 1

		-- finished torrents only show when they finished while the skin watched
		if not done or self.watched[ hash ] then
			self.watched[ hash ] = true

			items[ #items + 1 ] = {
				key          = 'qbit:' .. hash,
				source       = 'qBittorrent',
				id           = hash,
				name         = torrent.name,
				status       = statusOf( torrent ),
				progress     = torrent.progress,
				size         = torrent.size,
				speed        = torrent.dlspeed,
				eta          = torrent.eta ~= NO_ETA and torrent.eta or nil,
				metadata     = ( torrent.state or '' ):find( 'metaDL' ) ~= nil,
				savePath     = torrent.save_path,
				downloadPath = torrent.download_path,
				-- an incomplete torrent may be in its own download folder
				folder       = not done and ( torrent.download_path or '' ) ~= ''
					and torrent.download_path or torrent.save_path,
				link         = torrent.magnet_uri
			}
		end
	end

	return items
end


--- Read the torrents.
--
-- @param (function) callback `( state, items )`, the state is `'on'`, `'off'`
--   or `'login'` when it needs a login
function Qbit:list( callback )
	self:request( 'torrents/info', nil, function( response )
		if response.status <= 0 then
			return callback( 'off', {} )
		end

		if response.status == 401 or response.status == 403 then
			self.cookie = nil

			if self.user and self.password and not self.refused then
				return self:authenticate( function()
					callback( self.refused and 'login' or 'on', {} )
				end )
			end

			return callback( 'login', {} )
		end

		local torrents = response.ok and response:json()

		if not torrents then
			return callback( 'off', {} )
		end

		callback( 'on', self:toItems( torrents ))
	end )
end


-- qBittorrent 5 renamed `pause` and `resume` to `stop` and `start`
function Qbit:toggle( item, action, former, callback )
	local body = 'hashes=' .. item.id

	self:request( 'torrents/' .. action, body, function( response )
		if response.status == 404 then
			return self:request( 'torrents/' .. former, body, function( again )
				callback( again.ok or nil, 'HTTP ' .. again.status )
			end )
		end

		callback( response.ok or nil, 'HTTP ' .. response.status )
	end )
end


function Qbit:pause( item, callback )
	self:toggle( item, 'stop', 'pause', callback )
end


function Qbit:resume( item, callback )
	self:toggle( item, 'start', 'resume', callback )
end


--- Remove a torrent. The files stay on disk.
--
-- @param (table) item
-- @param (function) callback `( result, message )`
function Qbit:remove( item, callback )
	local body = 'hashes=' .. item.id .. '&deleteFiles=false'

	self:request( 'torrents/delete', body, function( response )
		callback( response.ok or nil, 'HTTP ' .. response.status )
	end )
end


--- Names and progress of the files of a torrent.
--
-- @param (table) item
-- @param (function) callback `( entries )`, `nil` when the list of files cannot
--   be read
function Qbit:entries( item, callback )
	self:request( 'torrents/files?hash=' .. item.id, nil, function( response )
		local files = response.ok and response:json()

		if not files then
			return callback( nil )
		end

		local entries = {}

		for _, file in ipairs( files ) do
			-- priority 0 is a file left out of the download
			if file.priority ~= 0 then
				entries[ #entries + 1 ] = {
					name     = file.name:match( '([^\\/]+)$' ) or file.name,
					progress = file.progress
				}
			end
		end

		callback( entries )
	end )
end


--- Files of a torrent on disk. Ask before removing it.
--
-- @param (table) item
-- @param (function) callback `( paths, root )`, `nil` when the list of files
--   cannot be read
function Qbit:files( item, callback )
	self:request( 'torrents/files?hash=' .. item.id, nil, function( response )
		local files = response.ok and response:json()

		if not files then
			return callback( nil )
		end

		-- an incomplete torrent may be in its own download folder
		local root = item.savePath

		if item.status ~= 'done' and item.downloadPath and item.downloadPath ~= '' then
			root = item.downloadPath
		end

		root = root:gsub( '[\\/]+$', '' )

		local paths = {}

		for _, file in ipairs( files ) do
			local path = root .. '\\' .. file.name

			paths[ #paths + 1 ] = path
			-- extension of incomplete files, when the option is on
			paths[ #paths + 1 ] = path .. '.!qB'
		end

		callback( paths, root )
	end )
end


--- Create the source. A refused login is not sent again, as qBittorrent bans
-- the address after a few failures.
--
-- @param (table) options `port`, `user`, `password` and `onRefused`, called
--   when the login is wrong
-- @return (table)
return function( options )
	return setmetatable({
		port      = options.port,
		url       = 'http://127.0.0.1:' .. options.port,
		user      = options.user,
		password  = options.password,
		onRefused = options.onRefused,
		watched   = {}
	}, Qbit )
end
