--- Shared helpers of the meter modules (`meter.utils`).
-- Method cloning, color parsing and log warnings used by `meter` and its
-- submodules.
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



--- Keep a color channel or alpha inside 0..255.
-- Easing functions may overshoot their target. Values in range are returned
-- unchanged (no rounding), and non numeric ones (variables, formulas) are
-- left for Rainmeter to resolve.
--
-- @param (number|string) value - Channel value.
-- @return (number|string) `0`, `255` or `value`.
--
-- @usage
-- utils.channel( -0.006 )  --> 0
-- utils.channel( 127.5 )   --> 127.5
function M.channel( value )
	local number = tonumber( value )

	if number and number < 0 then
		return 0
	end

	if number and number > 255 then
		return 255
	end

	return value
end



--- Normalize a Hex string to 6 or 8 digits.
--
-- @param (string) value - Candidate Hex color, with or without `#`.
-- @return (string|nil) Expanded Hex, or `nil` when `value` is not a Hex color.
local function hexDigits( value )
	local hex = value:match( '^%s*#?(%x+)%s*$' )

	if not hex then
		return nil
	end

	if #hex == 3 then
		return ( hex:gsub( '%x', '%0%0' ))
	end

	if #hex == 6 or #hex == 8 then
		return hex
	end

	return nil
end



--- Resolve a color into a string accepted by Rainmeter.
-- Strings that are neither Hex nor `"transparent"` (such as `"r,g,b"`,
-- variables or formulas) are returned unchanged.
--
-- @param (number|string) red - Red value, or a whole color string.
-- @param (number) [green] - Green value.
-- @param (number) [blue] - Blue value.
-- @param (number) [alpha] - Alpha value (0-255).
-- @return (string|nil) The color, or `nil` when the arguments are invalid.
--
-- @usage
-- utils.color( 255, 0, 0 )        --> "255,0,0"
-- utils.color( "f00" )            --> "ff0000"
-- utils.color( "transparent" )    --> "0,0,0,0"
function M.color( red, green, blue, alpha )
	if green == nil and blue == nil and alpha == nil then
		-- `rain:option` turns a digits-only Hex color into a number
		if type( red ) == 'number' then
			red = ( '%06d' ):format( red )
		end

		if type( red ) ~= 'string' then
			return nil
		end

		if red:lower():match( '^%s*transparent%s*$' ) then
			return '0,0,0,0'
		end

		return hexDigits( red ) or red
	end


	if red == nil or green == nil or blue == nil then
		return nil
	end

	local result = M.channel( red ) ..','.. M.channel( green ) ..','.. M.channel( blue )
	return alpha and ( result ..','.. M.channel( alpha )) or result
end



--- Resolve a color into its numeric components.
-- Accepts the same arguments as `color()`.
--
-- @return (number|nil) red - `nil` when the color cannot be decomposed.
-- @return (number) green
-- @return (number) blue
-- @return (number|nil) alpha - `nil` when the color has no alpha.
--
-- @usage local r, g, b, a = utils.rgba( "ff000080" )
function M.rgba( red, green, blue, alpha )
	local value = M.color( red, green, blue, alpha )

	if not value then
		return nil
	end

	if value:match( '^%x+$' ) and ( #value == 6 or #value == 8 ) then
		return
			tonumber( value:sub( 1, 2 ), 16 ),
			tonumber( value:sub( 3, 4 ), 16 ),
			tonumber( value:sub( 5, 6 ), 16 ),
			#value == 8 and tonumber( value:sub( 7, 8 ), 16 ) or nil
	end

	local r, g, b, a = value:match( '^%s*([%d%.]+)%s*,%s*([%d%.]+)%s*,%s*([%d%.]+)%s*,?%s*([%d%.]*)%s*$' )

	if not r then
		return nil
	end

	return tonumber( r ), tonumber( g ), tonumber( b ), tonumber( a )
end



return M
