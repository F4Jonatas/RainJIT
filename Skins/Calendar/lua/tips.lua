--- Tooltips of the buttons, drawn by the `tooltip` module. There is one on
-- screen at a time, next to the mouse, shown a moment after it stops on an area.
--
-- @module tips
-- @author F4Jonatas
-- @license GPL v2.0 License


local tooltip = require( 'tooltip' )
local meter   = require( 'meter'   )
local core    = require( 'core'    )


local M = {}


local BASE = {
	title           = false,
	font            = 'Segoe UI',
	fontSize        = 10,
	backdrop        = 'acrylic',
	backdropCorner  = 'round',
	backgroundColor = core.dark and 0x00000080 or 0xFFFFFFC0,
	textColor       = core.dark and 0xFFFFFFFF or 0x1E2026FF,
	dark            = core.dark,
	margin          = 8,
	maxWidth        = 300,
	fadeDuration    = 150,
	delay           = 350
}


local popup, owner



--- Removes the tooltip of the screen.
function M.hide()
	if popup then
		popup:destroy( BASE.fadeDuration )
		popup, owner = nil, nil
	end
end



--- Gives a meter a tooltip.
--
-- @param (string) name - Meter name.
-- @param (function) content - Returns the text. No text, no tooltip.
-- @param (function) [hover] - Receives `true` when the mouse enters the meter
--   and `false` when it leaves. A meter has one callback for each event.
function M.bind( name, content, hover )
	meter( name ):event( 'over leave', function( _, event )
		local over = event.type == 'over'

		if hover then
			hover( over )
		end

		if over then
			M.hide()

			local text = content()
			if not text then return end

			popup, owner = tooltip( text, BASE ), name

		-- the next meter may be entered before this one is left
		elseif owner == name then
			M.hide()
		end
	end)
end



return M
