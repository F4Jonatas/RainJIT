
--- String meter extension.
--
-- Provides helper methods for manipulating **Rainmeter String meters**.
-- This submodule adds convenience wrappers for common text-related options
-- such as `Text`, `Prefix`, and `Postfix`. From the base `meter` class it
-- exposes `event`, `update`, `show`, `hide` and `option`; the others are
-- reached through `.meter`.
--
-- Instances of this module are created automatically by the main
-- `meter` factory when the Rainmeter meter type is `"String"`.
--
-- @submodule meter.string
-- @release 0.2.2
-- @author F4Jonatas
-- @license GPL v2.0 License
-- @see https://docs.rainmeter.net/manual/meters/string/

local utils = require( 'meter.utils' )

local M = {}
M.__index = M


-- Inline setting types. `true` marks the types without parameters
local INLINE_TYPES = {
	face             = false,
	size             = false,
	color            = false,
	weight           = false,
	case             = false,
	characterspacing = false,
	stretch          = false,
	typography       = false,
	shadow           = false,
	gradientcolor    = false,
	gradientcolor1   = false,
	italic           = true,
	oblique          = true,
	underline        = true,
	strikethrough    = true,
	none             = true,
}



--- Get or set the main text content of the meter.
--
-- This method wraps the Rainmeter `Text` option for **String meters**.
--
-- When called with a value, it updates the text displayed by the meter.
-- When called without arguments, it returns the current text value.
--
-- Internally this method uses the Rainmeter `!SetOption` bang.
--
-- If the text option is not defined, the getter returns `nil`
-- instead of an empty string.
--
-- @tparam meter self Meter instance.
-- @tparam[opt] string value Text to display.
--
-- @treturn meter When used as a setter, returns the meter instance
-- allowing method chaining.
--
-- @treturn[2] string|nil When used as a getter, returns the current
-- text value or `nil` if not defined.
--
-- @usage
-- local meter = require("meter")
-- local text = meter("ClockText")
--
-- -- set text
-- text:text("Hello Rainmeter")
--
-- -- read current text
-- local value = text:text()
--
-- @usage
-- -- chaining example
-- meter("ClockText")
--     :text("Loading...")
--     :update()
--
-- @see https://docs.rainmeter.net/manual/meters/string/
-- @see https://docs.rainmeter.net/manual/bangs/#SetOption
--
function M:text( value )
	if value ~= nil then
		rain:bang( '!setOption', self.name, 'text', value )

	else
		local result = rain:option( self.name, 'text' )
		return result ~= '' and result or nil
	end

	return self
end



--- Get or set the alpha of the font color, keeping its RGB components.
-- Colors defined through `InlineSetting` are not supported.
--
-- @param (number) [value] - Alpha (0-255). Omit to use as getter.
-- @return (number|table) Current alpha (`255` when the color has none) when
--   used as getter, or the meter instance when used as setter.
--
-- @usage meter:fontalpha( 120 )
function M:fontalpha( value )
	local r, g, b, a = utils.rgba( rain:option( self.name, 'fontColor' ) or '0,0,0' )

	if not r then
		utils.warn( 'string:fontalpha() ignored: unsupported FontColor on "'.. self.name ..'"' )

		if value == nil then
			return nil
		end

		return self
	end

	if value == nil then
		return a or 255
	end

	rain:bang( '!setOption', self.name, 'fontColor', ('%s,%s,%s,%s'):format( r, g, b, utils.channel( value )))
	return self
end



--- Get or set the font color.
--
-- @param (number|string) [red] - Red value, or a whole color (`"r,g,b,a"`,
--   Hex or `"transparent"`). Omit to use as getter.
-- @param (number) [green] - Green value.
-- @param (number) [blue] - Blue value.
-- @param (number) [alpha] - Alpha value (0-255).
-- @return (string|table) Current color (`"0,0,0"` when unset) when used as
--   getter, or the meter instance when used as setter.
--
-- @usage
-- meter:fontcolor( 255, 0, 0 )
-- meter:fontcolor( "#f00" )
function M:fontcolor( red, green, blue, alpha )
	if red == nil then
		local result = rain:option( self.name, 'fontColor' )

		-- A digits-only Hex color is returned as a number by `rain:option`
		if type( result ) == 'number' then
			return ( '%06d' ):format( result )
		end

		return result or '0,0,0'
	end

	local color = utils.color( red, green, blue, alpha )

	if not color then
		utils.warn( 'string:fontcolor() ignored: invalid color for "'.. self.name ..'"' )
		return self
	end

	rain:bang( '!setOption', self.name, 'fontColor', color )
	return self
end





--- Get or set the text prefix of the meter.
--
-- This method wraps the Rainmeter `Prefix` option for **String meters**.
-- The prefix is displayed before the meter value or text content.
--
-- When called with a value, the prefix is updated using the
-- Rainmeter `!SetOption` bang. When called without arguments,
-- the current prefix is returned.
--
-- If the option is not defined, the getter returns `nil`
-- instead of an empty string.
--
-- @tparam meter self Meter instance.
-- @tparam[opt] string value Prefix text.
--
-- @treturn meter When used as a setter, returns the meter instance
-- allowing method chaining.
--
-- @treturn[2] string|nil When used as a getter, returns the current
-- prefix or `nil` if not defined.
--
-- @usage
-- local meter = require("meter")
-- local cpu = meter("CPUText")
--
-- cpu:prefix("CPU: ")
--
-- @usage
-- -- chaining example
-- meter("CPUText")
--     :prefix("CPU: ")
--     :text("14")
--     :postfix("%")
--     :update()
--
-- @see https://docs.rainmeter.net/manual/meters/string/
--
function M:postfix( value )
	if value ~= nil then
		rain:bang( '!setOption', self.name, 'postfix', value )

	else
		local result = rain:option( self.name, 'postfix' )
		return result ~= '' and result or nil
	end

	return self
end



--- Get or set the text postfix of the meter.
--
-- This method wraps the Rainmeter `Postfix` option for **String meters**.
-- The postfix is displayed after the meter value or text content.
--
-- When called with a value, the postfix is updated using the
-- Rainmeter `!SetOption` bang. When called without arguments,
-- the current postfix is returned.
--
-- If the option is not defined, the getter returns `nil`
-- instead of an empty string.
--
-- @tparam meter self Meter instance.
-- @tparam[opt] string value Postfix text.
--
-- @treturn meter When used as a setter, returns the meter instance
-- allowing method chaining.
--
-- @treturn[2] string|nil When used as a getter, returns the current
-- postfix or `nil` if not defined.
--
-- @usage
-- local meter = require("meter")
-- local cpu = meter("CPUText")
--
-- cpu:postfix("%")
--
-- @usage
-- meter("CPUText")
--     :prefix("CPU: ")
--     :text("14")
--     :postfix("%")
--     :update()
--
-- @see https://docs.rainmeter.net/manual/meters/string/
--
function M:prefix( value )
	if value then
		rain:bang( '!setOption', self.name, 'prefix', value )

	else
		local result = rain:option( self.name, 'prefix' )
		return
			result ~= ''
			and result
			or nil
	end

	return self
end



--- Get or set the inline options of the meter.
-- Each entry has one setting (`InlineSetting`) and the text it applies to
-- (`InlinePattern`, the whole string when unset).
--
-- Types with parameters: `face`, `size`, `color`, `weight`, `case`,
-- `characterspacing`, `stretch`, `typography`, `shadow`, `gradientcolor` and
-- `gradientcolor1`. Several parameters are separated by `|`.
--
-- Types without parameters: `italic`, `oblique`, `underline`, `strikethrough`
-- and `none`.
--
-- `false` disables the entry (`InlineSetting=None` or `InlinePattern=^$`). An
-- empty value is handled the same way, because removing the option would make
-- Rainmeter ignore every following entry.
--
-- @param (number) [index=1] - Inline entry (`1` = `InlinePattern`/`InlineSetting`).
--   Entries must be numbered without gaps.
-- @param (string) option - `"match"` for the pattern, one of the types above,
--   or `"inlineSetting"`/`"inlinePattern"` for the raw value.
-- @param (string|number|boolean) [value] - Value to set. Omit to use as getter.
--   Types without parameters take `true`. `color` also accepts Hex and
--   `"transparent"`.
-- @return (string|boolean|table|nil) When used as getter, the parameters of the
--   type (`true` for types without parameters), or `nil` when the entry is unset
--   or holds another type. The meter instance when used as setter.
--
-- @usage
-- meter:inline( 1, "match", "%d+" )
-- meter:inline( 1, "color", "f00" )
-- meter:inline( 2, "weight", 700 )
-- meter:inline( 3, "shadow", "1|1|2|000000" )
-- meter:inline( 4, "italic", true )
-- meter:inline( 4, "italic", false )   -- disables the entry
--
-- @see https://docs.rainmeter.net/manual/meters/string/inline/
function M:inline( index, option, value )
	if type( option ) ~= 'string' then
		utils.warn( 'string:inline() ignored: missing option name on "'.. self.name ..'"' )
		return value ~= nil and self or nil
	end

	local key       = option:lower()
	local flag      = INLINE_TYPES[ key ]
	local isPattern = key == 'match' or key == 'inlinepattern'
	local isRaw     = key == 'inlinepattern' or key == 'inlinesetting'

	if flag == nil and not isPattern and not isRaw then
		utils.warn( 'string:inline() ignored: unknown option "'.. option ..'" on "'.. self.name ..'"' )
		return value ~= nil and self or nil
	end

	index = tonumber( index ) or 1

	local name =
		( isPattern and 'inlinePattern' or 'inlineSetting' )
		.. ( index == 1 and '' or index )


	-- Getter
	if value == nil then
		local result = rain:option( self.name, name )

		if result == nil or result == '' then
			return nil
		end

		result = tostring( result )

		if key == 'match' or isRaw then
			return result
		end

		local kind, params = result:match( '^%s*([^|]-)%s*|%s*(.-)%s*$' )
		kind = kind or result:match( '^%s*(.-)%s*$' )

		if kind:lower() ~= key then
			return nil
		end

		if flag then
			return true
		end

		return params
	end


	-- Setter
	local setting = value

	if value == false or value == '' then
		setting = isPattern and '^$' or 'None'

	elseif flag then
		setting = key

	else
		if key == 'color' then
			setting = utils.color( value )
		end

		if type( setting ) ~= 'string' and type( setting ) ~= 'number' then
			utils.warn( 'string:inline() ignored: invalid "'.. key ..'" value on "'.. self.name ..'"' )
			return self
		end

		if flag == false then
			setting = key ..'|'.. setting
		end
	end

	rain:bang( '!setOption', self.name, name, setting )
	return self
end


return M
