--- Tooltip with the details of the battery, shown a moment after the pointer
-- stops on the skin.
--
-- @module details
-- @author F4Jonatas
-- @license GPL v2.0 License


local tooltip = require( 'tooltip' )
local timer   = require( 'timer' )
local health  = require( 'health' )


local DELAY = 400

-- share of the design capacity at which a battery is usually considered worn
local WORN = 0.8

local OPTIONS = {
	title           = 'Battery details',
	backdrop        = 'acrylic',
	backdropCorner  = 'round',
	backgroundColor = 0x00000080,
	dark            = true,
	fontSize        = 9,
	fadeDuration    = 150
}


local window, delay

local M = {}



--- Text of the tooltip.
--
-- @param (table) power - The `battery` module, for the battery saver.
-- @return (string)
function M.text( power )
	local info = health()

	if not info then
		return 'No battery information'
	end

	local lines = {}

	local function add( label, format, ... )
		lines[ #lines + 1 ] = label ..': '.. format:format( ... )
	end


	if info.design then
		add( 'Health', '%.0f%%', info.full / info.design * 100 )
		add( 'Capacity', '%.1f of %.1f Wh', info.full / 1000, info.design / 1000 )
	end

	if info.cycles then
		add( 'Cycles', '%d', info.cycles )
	end

	-- straight line from the design capacity, only a rough guide
	if info.design and info.cycles then
		local lost = info.design - info.full
		local left = info.full - info.design * WORN

		if left <= 0 then
			add( 'Wear', 'below %d%% of the design', WORN * 100 )

		elseif lost > 0 then
			add( 'Cycles to 80%', '~%d (estimate)', left * info.cycles / lost )
		end
	end

	if info.rate and info.rate > 0 then
		add( 'Charging at', '%.1f W', info.rate / 1000 )

	elseif info.rate and info.rate < 0 then
		add( 'Drawing', '%.1f W', -info.rate / 1000 )
	end

	if info.voltage then
		add( 'Voltage', '%.2f V', info.voltage / 1000 )
	end

	if info.temperature then
		add( 'Temperature', '%.0f °C', info.temperature )
	end

	if power.SystemStatusFlag == 1 then
		add( 'Battery saver', 'on' )
	end

	if info.name then
		local model = info.manufacturer and ( info.manufacturer ..' '.. info.name ) or info.name
		add( 'Model', '%s (%s)', model, info.chemistry or '?' )
	end

	return table.concat( lines, '\n' )
end



--- Give a meter the tooltip.
--
-- @param (table) target - Meter instance.
-- @param (table) power - The `battery` module.
--
-- @usage details.bind( body, battery )
function M.bind( target, power )
	local function show()
		local value = M.text( power )

		if window then
			window:update( value )
		else
			window = tooltip( value, OPTIONS )
		end
	end


	target:event( 'over', function()
		if not delay then
			delay = timer.after( DELAY, show )
		end

		delay:restart()
	end )


	target:event( 'leave', function()
		if delay then
			delay:cancel()
		end

		if window then
			window:hide()
		end
	end )


	target:update()
end


return M
