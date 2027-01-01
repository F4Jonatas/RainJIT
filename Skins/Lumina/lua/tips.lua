--- Tooltips of the skin, drawn by the `tooltip` module. There is one on screen
-- at a time, next to the mouse, shown a moment after it stops on a meter.
--
-- @module tips
-- @author F4Jonatas
-- @license GPL v2.0 License


local tooltip = require( 'tooltip' )


local M = {}


-- look of every tooltip, colors as written in Rainmeter
local BASE = {
	font            = 'Segoe UI',
	fontSize        = 10,
	titleFontSize   = 11,
	textColor       = tostring( rain:var( 'COLOR_TEXT' )),
	backgroundColor = '20,20,20,245',
	borderColor     = '255,255,255,48',
	radius          = 8,
	margin          = 12,
	maxWidth        = 340,
	fadeDuration    = 120,
	delay           = 350,
	iconSize        = 22,
	-- names for `[text]{name}`
	styles          = {
		up     = tostring( rain:var( 'COLOR_UP'    )),
		down   = tostring( rain:var( 'COLOR_DOWN'  )),
		muted  = tostring( rain:var( 'COLOR_MUTED' )),
		accent = tostring( rain:var( 'AccentColor' ))
	}
}

local popup, owner



--- Make a text from the network safe to be written in a tooltip.
M.escape = tooltip.escape



--- Markdown table of two columns: names at the left, values at the right.
--
-- @param (table) rows - List of `{ name, value }`. A row without value is left out.
-- @return (string)
--
-- @usage tips.table({ { 'High', '31°C' }, { 'Low', '24°C' } })
function M.table( rows )
	local lines = { '|:--|--:|' }

	for _, row in ipairs( rows ) do
		if row[2] then
			lines[ #lines + 1 ] = '| ' .. row[1] .. ' | ' .. row[2] .. ' |'
		end
	end

	return table.concat( lines, '\n' )
end



--- Remove the tooltip of the screen.
function M.close()
	if popup then
		popup:destroy( BASE.fadeDuration )
		popup, owner = nil, nil
	end
end



--- Give a meter a tooltip.
--
-- @param (table) target - Meter instance.
-- @param (function|nil) content - Returns the Markdown text and, optionally, a
--   table of tooltip options (`title`, `icon`...). No text, no tooltip.
-- @param (function) [enter] - Also called when the mouse enters the meter.
-- @param (function) [leave] - Also called when the mouse leaves the meter.
--
-- @usage
-- tips.bind( meter( 'pin' ), function()
-- 	return 'Change the location'
-- end )
function M.bind( target, content, enter, leave )
	target:event( 'over', function()
		if enter then
			enter()
		end

		local text, extra

		if content then
			text, extra = content()
		end

		if not text then
			return
		end

		M.close()

		local options = {}

		for name, value in pairs( BASE ) do
			options[ name ] = value
		end

		for name, value in pairs( extra or {} ) do
			options[ name ] = value
		end

		popup, owner = tooltip( text, options ), target
	end )


	target:event( 'leave', function()
		if leave then
			leave()
		end

		if owner == target then
			M.close()
		end
	end )
end


return M
