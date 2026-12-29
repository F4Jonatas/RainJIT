--- Shared helpers of the meter modules (`meter.utils`).
-- Method cloning, color parsing and log warnings used by `meter` and its
-- submodules. The color functions live in the `cor` module: `channel`, `color`
-- and `rgba` are the same functions.
--
-- Accepted color formats:
--
--  `255, 0, 0` or `255, 0, 0, 120`      RGB(A) as separate numbers
--  `"255,0,0,120"`                      RGB(A) string
--  `"ff0000"`, `"#f00"`, `"ff000080"`   Hex with 3, 6 or 8 digits
--  `"transparent"`
--
-- @submodule meter.utils
-- @release 0.1.0
-- @author F4Jonatas
-- @license GPL v2.0 License


local cor = require( 'cor' )

local M = {}


-- Base meter methods available on a submodule. Any other is reached through `.meter`
local CLONED_METHODS = { 'event', 'update', 'show', 'hide', 'option' }



--- Write a warning to the Rainmeter log.
--
-- @param (string) message - Text to log.
--
-- @usage utils.warn( 'event "foo" does not exist' )
function M.warn( message )
	print.warn( '[meter] '.. message )
end



--- Copy the methods listed in `CLONED_METHODS` from a base meter instance.
-- Each call is delegated to `super`. When the method returns `super` (a
-- setter), `class` is returned instead, so chaining stays on the submodule;
-- any other result (a getter) is returned as is. Event callbacks receive
-- `class`.
--
-- @param (table) class - Submodule instance that receives the methods.
-- @param (table) super - Base meter instance.
-- @return (table) `class`
--
-- @usage utils.clone({ name = name, meter = base }, base )
function M.clone( class, super )
	for _, key in ipairs( CLONED_METHODS ) do
		-- the wrapper drops its first argument (class) and calls super:method(...)
		class[ key ] = function( _, ... )
			local ok, result = pcall( super[ key ], super, ... )

			if not ok then
				M.warn( tostring( result ))
				return class
			end

			if result == super then
				return class
			end

			return result
		end
	end


	local event = class.event

	class.event = function( self, events, callback )
		if type( callback ) == 'function' then
			local registered = callback

			callback = function( _, response )
				return registered( class, response )
			end
		end

		return event( self, events, callback )
	end

	return class
end



-- Color helpers, kept here for the meter modules. See `cor` for their
-- documentation.
M.channel = cor.channel
M.color   = cor.color
M.rgba    = cor.rgba


return M
