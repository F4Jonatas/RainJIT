--- Shared helpers of the skin: theme colors, saved settings and buttons.
--
-- @module ui
-- @author F4Jonatas
-- @license GPL v2.0 License


local meter = require( 'meter' )
local tips  = require( 'tips'  )


local M = {}


--- Include file where the settings of the user are saved.
M.SETTINGS = 'inc\\settings.inc'

M.accent = tostring( rain:var( 'AccentColor' ) or '235,168,68' )
M.text   = tostring( rain:var( 'COLOR_TEXT'  ))
M.muted  = tostring( rain:var( 'COLOR_MUTED' ))
M.up     = tostring( rain:var( 'COLOR_UP'    ))
M.down   = tostring( rain:var( 'COLOR_DOWN'  ))

-- fill of the round buttons, at rest and under the mouse
local BUTTON_REST  = '255,255,255,16'
local BUTTON_HOVER = '255,255,255,48'



--- Keep a setting in memory, for the input boxes, and in the settings file.
--
-- @param (string) name - Variable name.
-- @param (string|number) value
--
-- @usage ui.save( 'TempUnit', 'F' )
function M.save( name, value )
	rain:var( name, value )
	rain:var( name, value, M.SETTINGS )
end



--- Apply the pending options of a group of meters and draw the skin.
--
-- @param (string) group - Meter group, as in the `.ini`.
function M.commit( group )
	rain:bang( 'updateMeterGroup', group )
	rain:bang( 'redraw' )
end



--- Apply the pending options of one meter and draw the skin.
--
-- @param (table) target - Meter instance.
function M.touch( target )
	target:update()
	rain:bang( 'redraw' )
end



--- Open an input box of the skin.
--
-- @param (string) name - `InputText` measure.
function M.ask( name )
	rain:bang( 'updateMeasure', name )
	rain:bang( 'commandMeasure', name, 'ExecuteBatch 1' )
end



--- Give a round button its hover, tooltip and action.
--
-- @param (string) name - Shape meter behind the icon of the button.
-- @param (function) action - Called on a left click.
-- @param (function|nil) content - Text of the tooltip, see `tips.bind`.
--
-- @usage ui.button( 'btnSettings', openSettings, function() return 'Settings' end )
function M.button( name, action, content )
	local target = meter( name )

	local function paint( color )
		target:fill( color )
		M.touch( target )
	end


	tips.bind( target, content,
		function() paint( BUTTON_HOVER ) end,
		function() paint( BUTTON_REST  ) end
	)

	target:event( 'leftup', action )
	target:update()
end


return M
