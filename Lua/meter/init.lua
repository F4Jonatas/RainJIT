
--
-- Rainmeter Meter manipulation module.
--
-- Provides an object-oriented wrapper around Rainmeter meters,
-- allowing scripts to query and modify meter properties, attach
-- mouse events, and dynamically load specialized meter handlers.
--
-- The module acts as a factory that returns a meter instance
-- corresponding to the meter type defined in the Rainmeter skin.
--
-- Supported built-in meter types include:
--  String
--  Image
--  Shape
--
-- Additional meter types can be supported through submodules.
--
-- @module meter
-- @release 2.5.1
-- @author F4Jonatas
-- @license GPL v2.0 License


local utils = require( 'meter.utils' )


--- Registered listeners, shared by every instance of a meter.
-- `LISTENERS[ meterKey ][ event ] = { callback, self, original }`, where
-- `original` is the action the meter had before the first registration.
local LISTENERS = {}


--- Build the registry key of a meter.
-- Rainmeter names are case-insensitive, and the key travels inside a bang,
-- so spaces, colons, quotes and backslashes are replaced.
--
-- @param (string) name - Meter name.
-- @return (string) Registry key.
local function meterKey( name )
	local key = name:lower():gsub( '[%s:\'\\]', '_' )
	return key
end


--- Internal Rainmeter event dispatcher.
-- This function is invoked indirectly through Rainmeter
-- `!commandMeasure` bangs when a mouse action occurs on a meter.
-- It resolves the stored callback and invokes it with a structured
-- event object.
--
-- The event object contains information about the action type and,
-- when available, cursor coordinates.
--
-- @param (string) target - Meter registry key
-- @param (string) action - Event type (eg: `"leftup"`, `"over"`, `"wheelup"`)
-- @param (number) mousex - Cursor X position in pixels
-- @param (number) mousey - Cursor Y position in pixels
-- @param (number) mousexs - Cursor X position in percentage
-- @param (number) mouseys - Cursor Y position in percentage
function METERONMESSAGE( target, action, mousex, mousey, mousexs, mouseys )
	local listener = LISTENERS[ target ] and LISTENERS[ target ][ action ]

	if listener then
		local response = {
			type = action
		}

		-- only in keydow ou keyup
		if mousex and mousex:match( '^(%d+)$' ) then
			response.cursor = {
				left  = tonumber( mousex ),
				leftp = tonumber( mousexs ),
				top   = tonumber( mousey ),
				topp  = tonumber( mouseys )
			}
		end


		listener.callback( listener.self, response )
	end
end




--- Rainmeter mouse event mapping.
-- Maps simplified event identifiers used by this module
-- to the corresponding Rainmeter meter options.
--
-- @see https://docs.rainmeter.net/manual/mouse-actions/
local listEvents = {
	over         = 'MouseOverAction',
	leave        = 'MouseLeaveAction',
	wheelup      = 'MouseScrollUpAction',
	wheeldown    = 'MouseScrollDownAction',
	wheelleft    = 'MouseScrollLeftAction',
	wheelright   = 'MouseScrollRightAction',
	leftup       = 'LeftMouseUpAction',
	leftdown     = 'LeftMouseDownAction',
	leftdouble   = 'LeftMouseDoubleClickAction',
	rightup      = 'RightMouseUpAction',
	rightdown    = 'RightMouseDownAction',
	rightdouble  = 'RightMouseDoubleClickAction',
	middleup     = 'MiddleMouseUpAction',
	middledown   = 'MiddleMouseDownAction',
	middledouble = 'MiddleMouseDoubleClickAction',
	x1up         = 'X1MouseUpAction',
	x1down       = 'X1MouseDownAction',
	x1double     = 'X1MouseDoubleClickAction',
	x2up         = 'X2MouseUpAction',
	x2down       = 'X2MouseDownAction',
	x2double     = 'X2MouseDoubleClickAction',
}



--- Internal helper for dimension properties.
-- Provides getter/setter behavior for position and size
-- attributes (`X`, `Y`, `W`, `H`) of a Rainmeter meter.
--
-- @param (table) self - Meter instance.
-- @param (string|number) prop - Meter property (`X`, `Y`, `W`, `H`).
-- @param (string) [value] - value to assign.
-- @return (string|table) Current value when used as getter, or meter instance when used as setter.
local function dimension( self, prop, value )
	if value == nil then
		return rain:var( '[' ..self.name.. ':' ..prop.. ']' )
	end

	rain:bang( '!setOption', self.name, prop, value )
	return self
end


--- Internal helper to compute and apply the transformation matrix.
-- Combines uniform scale (applied from the meter's center) with
-- user-defined X/Y translation into a single Rainmeter
-- `TransformationMatrix` value, then applies it via `!SetOption`.
--
-- Reads `self._scale`, `self._userTx` and `self._userTy` (all default to a
-- neutral value when unset), so it can be called safely even before
-- `scale()` or `translatex()`/`translatey()` have been used.
--
-- The origin of `TransformationMatrix` is the top-left of the skin window,
-- so the meter position is part of its center. Position and size are read
-- on each call, as they are not affected by the matrix.
--
-- @param (table) self - Meter instance.
-- @return (string) The resulting matrix string that was applied.
local function updateMatrix( self )
	local scale = tonumber( self._scale ) or 1
	local TX    = tonumber( self._userTx ) or 0
	local TY    = tonumber( self._userTy ) or 0

	-- Translation required to maintain the center (scale from the center)
	if scale ~= 1 then
		local function read( prop )
			return tonumber( rain:var( '[&'.. self.name ..':'.. prop ..']' )) or 0
		end

		TX = TX + ( read( 'X' ) + read( 'W' ) / 2 ) * ( 1 - scale )
		TY = TY + ( read( 'Y' ) + read( 'H' ) / 2 ) * ( 1 - scale )
	end

	-- fixed decimals: Rainmeter does not accept exponent notation
	local matrix = string.format( '%.7f;0;0;%.7f;%.7f;%.7f', scale, scale, TX, TY )
	rain:bang( '!setOption', self.name, 'transformationMatrix', matrix )
	return matrix
end



--- Base meter class.
-- All meter objects inherit from this prototype. It exposes
-- common functionality shared by all meter types.
--
-- Instances are created indirectly through the module factory:
--
-- @usage
-- local meter = require("meter")
-- local clock = meter("ClockMeter")   -- a String meter
--
-- -- String, Image and Shape instances reach the base methods through `.meter`
-- clock.meter:left(100)
-- clock.meter:top(50)
-- clock:show()
local meter = {}
meter.__index = meter


--- Register, dispatch, or remove meter events.
-- This method manages mouse event handlers attached to a meter.
--
-- Behavior depends on the arguments provided. Each event of a meter holds one
-- callback: registering again replaces it. The action defined by the skin is
-- kept, runs before the callback, and is restored when the event is removed.
-- Removing an event that has no callback does nothing.
--
-- @param (string) events - Event name or multiple events separated by spaces
-- @param (function|boolean|nil) [callback] - Function executed when the event
--   occurs, `false` to remove it, or `nil` to trigger it
-- @return (table) Meter instance
--
-- **Register event**
-- @usage
-- meter:event("leftup", function(self, event)
--   print(event.type)
-- end)
--
-- **Trigger existing event**
-- @usage meter:event("leftup")
--
-- **Remove event**
-- @usage meter:event("leftup", false)
function meter:event( events, callback )
	local key = meterKey( self.name )

	for action in string.gmatch( events, '[^%s]+' ) do
		local option    = listEvents[ action ]
		local listeners = LISTENERS[ key ]
		local listener  = listeners and listeners[ action ]

		if not option then
			utils.warn( 'event "'.. action ..'" does not exist' )


		-- fire event
		elseif callback == nil then
			if listener then
				rain:bang(
					'!commandMeasure',
					rain.name,
					"METERONMESSAGE('".. key .."','".. action .."')"
				)

			else
				utils.warn( 'event "'.. action ..'" of "'.. self.name ..'" has no callback to trigger' )
			end


		-- remove event
		elseif callback == false then
			if listener then
				rain:bang( '!setOption', self.name, option, listener.original )
				listeners[ action ] = nil
			end


		-- register event
		elseif type( callback ) == 'function' then
			local original = listener and listener.original

			-- read the skin action only once, so commands never accumulate
			if not original then
				original = tostring( rain:option( self.name, option ) or '' )

				if original ~= '' and original:sub( 1, 1 ) ~= '[' then
					original = '['.. original ..']'
				end
			end

			if not listeners then
				listeners = {}
				LISTENERS[ key ] = listeners
			end

			listeners[ action ] = { callback = callback, self = self, original = original }

			rain:bang(
				'!setOption',
				self.name,
				option,
				original ..
				"[!commandMeasure ".. rain.name .." METERONMESSAGE('".. key .."','".. action .."','$MouseX$','$MouseY$','$MouseX:%$','$MouseY:%$')]"
			)


		else
			utils.warn( 'event "'.. action ..'" ignored: callback must be a function, false or nil' )
		end
	end

	return self
end



--- Get or set a Rainmeter meter option.
-- Provides direct access to the underlying Rainmeter
-- `!SetOption` bang while also allowing option retrieval.
--
-- @param (string) option - Name of the meter option.
-- @param (string|number|nil) [value] - Optional value to assign.
-- @param (string) [config] - Optional configuration scope.
-- @return (string|table|nil) Returns option value when used as getter or meter instance when used as setter.
--
-- **Getter**
-- @usage local text = meter:option("Text")
--
-- **Setter**
-- @usage meter:option("Text","Hello World")
--
-- @see https://docs.rainmeter.net/manual/bangs/#SetOption
function meter:option( option, value, config )
	if value ~= nil then
		rain:bang( '!setOption', self.name, option, value )
		return self
	end

	return rain:option( self.name, option )
end



--- Get or set a meter's MeterStyle option.
-- Allows a meter to inherit options from one or more "parent" sections
-- (meters or MeterStyle sections), joined by pipes (`|`). Passing `'+'`
-- inside the array inserts the meter's current MeterStyle value at that
-- exact position, preserving order relative to the other entries.
--
-- @param (table|nil) [value] - Array of style names to set.
--   Use `'+'` as an entry to insert the existing MeterStyle value at that position. Omit to just read the current value.
-- @return (string|table) Returns the current MeterStyle string when used as getter, or the meter instance when used as setter.
--
-- **Getter**
-- @usage local style = meter:styles()
--
-- **Setter**
-- @usage meter:styles({ "MyFirstParent", "MySecondParent" })
-- @usage meter:styles({ "+", "NewStyle" })
-- @usage meter:styles({ "NewStyle", "+" })
--
-- @see https://docs.rainmeter.net/manual/meters/general-options/#MeterStyle
-- @see https://docs.rainmeter.net/manual/meters/general-options/meterstyles/
function meter:styles( value )
	if value ~= nil then
		local styles = rain:option( self.name, 'meterStyle' ) or ''
		local parts = {}

		for _, style in ipairs( value ) do
			if style == '+' then
				if styles ~= '' then
					table.insert( parts, styles )
				end
			else
				table.insert( parts, style )
			end
		end

		rain:bang( '!setOption', self.name, 'meterStyle', table.concat( parts, '|' ))
		return self
	end

	return rain:option( self.name, 'meterStyle' )
end



-- @see https://docs.rainmeter.net/manual/meters/general-options/tooltips/
function meter:tooltip( text, title )
	if text then
		rain:bang( '!setOption', self.name, 'toolTipText', text )

		if title then
			rain:bang( '!setOption', self.name, 'toolTipTitle', title )
		end

		return self
	end


	return {
		text  = rain:option( self.name, 'toolTipText' ),
		title = rain:option( self.name, 'toolTipTitle' )
	}

end



--- Get or set the meter Y position.
-- @param (string|number) value - Optional new Y coordinate.
-- @return (string|table) Current value or meter instance.
function meter:top( value )
	return dimension( self, 'Y', value )
end



--- Get or set the meter X position.
-- @param (string|number) value - Optional new X coordinate.
-- @return (string|table) Current value or meter instance.
function meter:left( value )
	return dimension( self, 'X', value )
end



--- Get or set the meter width.
-- @param (string|number) value - Optional new width.
-- @return (string|table) Current value or meter instance.
function meter:width( value )
	return dimension( self, 'W', value )
end



--- Get or set the meter height.
-- @param (string|number) value - Optional new height.
-- @return (string|table) Current value or meter instance.
function meter:height( value )
	return dimension( self, 'H', value )
end



--- Get or set the vertical translation offset.
-- Translation composes with any active `scale()` — updating this
-- value recalculates the full transformation matrix rather than
-- overwriting it, so scale and translation stay in sync.
--
-- @param (number) [value] - Vertical offset in pixels. Omit to use as getter.
-- @return (number|table) Current offset (default `0`) when used as getter,
--   or the meter instance when used as setter.
--
-- @usage
-- meter:translatey(10)     -- setter
-- local ty = meter:translatey() -- getter
function meter:translatey( value )
	if value ~= nil then
		self._userTy = value
		updateMatrix( self )
		return self

	else
		return self._userTy or 0
	end
end




--- Get or set the horizontal translation offset.
-- Translation composes with any active `scale()` — updating this
-- value recalculates the full transformation matrix rather than
-- overwriting it, so scale and translation stay in sync.
--
-- @param (number) [value] - Horizontal offset in pixels. Omit to use as getter.
-- @return (number|table) Current offset (default `0`) when used as getter,
--   or the meter instance when used as setter.
--
-- @usage
-- meter:translatex(10)     -- setter
-- local tx = meter:translatex() -- getter
function meter:translatex( value )
	if value ~= nil then
		self._userTx = value
		updateMatrix( self )
		return self

	else
		return self._userTx or 0
	end
end




--- Get or set uniform scale, applied from the meter's center.
-- Composes with any active translation (`translatex()`/`translatey()`)
-- via the shared transformation matrix. The mouse area of the meter is not
-- scaled by Rainmeter.
--
-- @param (number) [value] - Scale factor (e.g. `1.5`). Omit to use as getter.
-- @return (number|table) Current scale factor when used as getter,
--   or the meter instance when used as setter.
--
-- @usage
-- meter:scale(1.5)     -- setter
-- local s = meter:scale() -- getter
function meter:scale( value )
	if value == nil then
		return self._scale
	end

	self._scale = value
	updateMatrix( self )
	return self
end




--- Update the meter.
-- Forces Rainmeter to re-evaluate variables and measures
-- referenced by the meter.
--
-- Rainmeter may keep what it already loaded when nothing changed in the meter,
-- for example an image file replaced on disk under the same name.
-- `update(true)` first writes to an option the meter does not use (`ImageName`
-- on String meters, `Text` on the others), so the meter counts as changed and
-- is read again while its content stays the same. Unlike `DynamicVariables=1`,
-- which costs on every update, this is only paid when called.
--
-- @param (boolean) [force] - When `true`, marks the meter as changed before
--   updating it.
-- @return (table) meter
--
-- @usage
-- meter:update()
--
-- -- a new cover was downloaded over the previous file
-- meter:update(true)
--
-- https://docs.rainmeter.net/manual/bangs/#UpdateMeter
function meter:update( force )
	-- Force update. The option written is on purpose one the meter type ignores:
	-- swapping them would erase the content of the meter
	if force == true then
		if self.type ~= 'string' then
			rain:bang( '!setOption', self.name, 'text', '""' )
		else
			rain:bang( '!setOption', self.name, 'imageName', '""' )
		end
	end


	rain:bang( '!updateMeter', self.name )
	return self
end




--- Hide the meter.
-- Equivalent to the Rainmeter `!HideMeter` bang.
--
-- @return (table) meter
--
-- @usage meter:hide()
-- @see https://docs.rainmeter.net/manual/bangs/#ShowHideToggleMeter
function meter:hide()
	rain:bang( '!hideMeter', self.name )
	return self
end



--- Show the meter.
-- Equivalent to the Rainmeter `!ShowMeter` bang.
--
-- @return (table) meter
--
-- @usage meter:show()
-- @see https://docs.rainmeter.net/manual/bangs/#ShowHideToggleMeter
function meter:show()
	rain:bang('!showMeter', self.name )
	-- rain:bang('!setOption', self.name, 'hidden', 0 )
	return self
end









return setmetatable({}, {
	-- @param index is for module shape
	__call = function( self, name, index )
		local ok, tipo = pcall( string.lower, rain:option( name, 'meter' ))

		if not ok then
			error( 'Invalid meter "'.. name ..'"' )
		end


		local meta = {
			name  = name,
			type  = tipo,
			super = meter
		}

		meta.inherit = setmetatable({ meter = meta }, require( 'meter.inherit' ))


		-- submodules expose only the cloned methods, the base stays in `.meter`
		if tipo == 'string' or tipo == 'image' then
			local module = require( 'meter.'.. tipo )
			local base   = setmetatable( meta, meter )
			local class  = utils.clone({ name = name, type = tipo, meter = base }, base )

			return setmetatable( class, module )
		end

		if tipo == 'shape' then
			local module = require( 'meter.shape' )
			return module( setmetatable( meta, meter ), name, index )
		end

		return setmetatable( meta, meter )
	end
})
