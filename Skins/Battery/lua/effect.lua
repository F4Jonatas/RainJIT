--- Glass effect of the skin window, shared by the variants of this skin. The
-- choice is saved in the depot and changed by the context menu.
--
-- @module effect
-- @author F4Jonatas
-- @license GPL v2.0 License


local depot = require( 'depot' )
local glass = require( 'glass' )


local dp = depot()

local M = {}


local function apply( enabled )
	if enabled then
		glass( rain.hwnd, { effect  = 'acrylic', corners = 'round' })
	else
		-- without options every effect of the window is removed
		glass( rain.hwnd )
	end
end



--- Apply the saved choice. Call it from `rain:init()`.
function M.init()
	if dp:get( 'glass', true ) then
		apply( true )
	end
end



--- Turn the effect on or off and save the choice.
function M.toggle()
	local enabled = not dp:get( 'glass', true )
	local ok, reason = dp:set( 'glass', enabled )

	if not ok then
		print.warn( 'Battery: the "glass" option was not saved: '.. tostring( reason ))
	end

	apply( enabled )
end


return M
