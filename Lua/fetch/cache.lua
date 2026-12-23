--- fetch.cache
--
-- GET requests that only download the body when it changed on the server.
--
-- The first request of a URL stores the response together with its `ETag` and
-- `Last-Modified` headers. The next ones send them back (`If-None-Match` and
-- `If-Modified-Since`): a server that supports them answers `304`, without a
-- body, and the stored response is delivered instead.
--
-- The store lives in memory, so it is lost when the skin is reloaded. A URL
-- whose server sends neither header is downloaded every time.
--
-- @usage
--   local fetch = require( 'fetch.cache' )
--
--   fetch.cache( 'https://example.com/feed.xml', function( response, changed )
--     if response.ok and changed then
--       print( 'New content' )
--     end
--   end )
--
-- @submodule fetch.cache
-- @author F4Jonatas
-- @license GPL v2.0 License
-- @release 1.0.0

local fetch = require( 'fetch' )


-- url -> { response, etag, modified }
local store = {}


-- Shallow copy of a table (or nil), so the tables of the caller never change.
local function copy( source )
	local result = {}

	for key, value in pairs( source or {} ) do
		result[ key ] = value
	end

	return result
end


--- fetch.cache( url [, options], callback )
--
-- Starts an asynchronous GET for `url`, conditional when it was stored before.
--
-- The callback receives three values:
--
-- * `response` - the new response, or the stored one after a `304`;
-- * `changed`  - `true` only when new content was downloaded successfully;
-- * `received` - what the server answered now (status `304` when unchanged).
--
-- @param (table) _ - The `fetch.cache` table.
-- @param (string) url - The request URL, also the key of the store.
-- @param (table|nil) options - Fetch options; only GET requests are accepted.
-- @param (function) callback - `callback( response, changed, received )`
--
-- @return The fetch request object (it can be cancelled).
--
-- @usage
--   fetch.cache( url, { headers = { ['User-Agent'] = 'MySkin/1.0' } },
--     function( response, changed, received )
--       print( received.status, changed, #response:text() )
--     end )
local function request( _, url, options, callback )
	if type( options ) == 'function' then
		callback, options = options, nil
	end

	if type( callback ) ~= 'function' then
		error( "fetch.cache: 'callback' must be a function", 2 )
	end

	options = copy( options )

	if options.method and options.method:upper() ~= 'GET' then
		error( 'fetch.cache: only GET requests can be cached', 2 )
	end

	local saved = store[ url ]
	options.headers = copy( options.headers )

	if saved then
		options.headers[ 'If-None-Match' ]     = saved.etag
		options.headers[ 'If-Modified-Since' ] = saved.modified
	end

	return fetch.async( url, options ):send( function( _, response )
		-- Not modified: the server sent no body
		if saved and response.status == 304 then
			callback( saved.response, false, response )
			return
		end

		-- A failed request keeps what was stored before
		if response.ok then
			local headers  = response:headers()
			local etag     = headers[ 'etag' ]
			local modified = headers[ 'last-modified' ]

			if etag or modified then
				store[ url ] = { response = response, etag = etag, modified = modified }
			else
				store[ url ] = nil
			end
		end

		callback( response, response.ok, response )
	end)
end


--- fetch.cache.clear( [url] )
--
-- Forgets one stored URL, or all of them, so the next request downloads again.
--
-- @param (string|nil) url
--
-- @usage
--   fetch.cache.clear( 'https://example.com/feed.xml' )
--   fetch.cache.clear()
local function clear( url )
	if url then
		store[ url ] = nil
	else
		store = {}
	end
end


fetch.cache = setmetatable( { clear = clear }, { __call = request })

return fetch
