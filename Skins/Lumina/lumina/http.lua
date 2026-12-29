--- HTTP transport: the only module that knows how requests are made.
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
-- @module lumina.http

local fetch = require( 'fetch' )

local M = {}

M.UA_APP     = 'LuminaDeskRainmeter/1.0'
M.UA_BROWSER = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36'

--- Total request deadline in milliseconds.
M.timeout = 20000



--- Performs an asynchronous HTTP GET.
-- The callback runs from the Rainmeter message loop, not from `rain:update`.
-- @param (string) url
-- @param (string) userAgent
-- @param (function) callback - `callback( response )`
-- @param (table|nil) extra - Any other fetch option (e.g. `httpVersion`)
function M.Get( url, userAgent, callback, extra )
	local opts = {
		headers = { ['User-Agent'] = userAgent },
		timeout = M.timeout
	}

	for k, v in pairs( extra or {} ) do
		opts[ k ] = v
	end

	fetch.async( url, opts ):send( function( _, response )
		callback( response )
	end)
end



-- A JSON `null` is decoded as `json.null`, which is truthy and is not a number
-- nor a string. Values from a response are therefore checked by type (numbers
-- go through `tonumber`, which returns nil for it).

--- Returns a JSON array or object, or an empty table when missing or `null`.
function M.Table( value )
	return type( value ) == 'table' and value or {}
end


--- Returns a JSON string, or nil when missing or `null`.
function M.Text( value )
	return type( value ) == 'string' and value or nil
end



--- Writes a failed request to the Rainmeter log.
-- Transport failures use negative statuses with the reason in `response.error`;
-- server failures only have the HTTP status.
-- @param (string) tag - Short name of the request
-- @param (userdata) response
function M.LogFetchError( tag, response )
	local reason = 'invalid response'

	if response.status < 0 then
		reason = string.format( 'request failed (%d): %s', response.status, response.error )

	elseif not response.ok then
		reason = 'HTTP ' .. response.status
	end

	print.error( string.format( '[LuminaDesk:%s] %s', tag, reason ))
end



return M
