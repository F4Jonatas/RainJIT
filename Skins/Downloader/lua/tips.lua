--- Tooltips of the Downloader skins, drawn by the `tooltip` module. There is one
-- on screen at a time, next to the mouse, shown a moment after it stops on a
-- meter. Its text is Markdown: names that come from outside go through `escape`.
--
-- @module tips
-- @author F4Jonatas
-- @license GPL v2.0 License

local tooltip = require( 'tooltip' )
local meter   = require( 'meter' )


local M = {}


local BASE = {
	font            = 'Segoe UI',
	fontSize        = 10,
	titleFontSize   = 11,
	backdrop        = 'acrylic',
	backdropCorner  = 'round',
	backgroundColor = 0x00000080,
	dark            = true,
	margin          = 12,
	maxWidth        = 360,
	fadeDuration    = 150,
	delay           = 400
}


-- tooltip on screen, its meter, what writes it and what it says
local popup, owner, content, written


--- Text safe to be read as Markdown.
M.escape = tooltip.escape


--- Meter of the tooltip on screen, or `nil`.
--
-- @return (string|nil)
function M.owner()
	return owner
end


--- Remove the tooltip of the screen.
function M.hide()
	if popup then
		popup:destroy( BASE.fadeDuration )
		popup, owner, content, written = nil, nil, nil, nil
	end
end


--- Write the tooltip again when what it says has changed.
function M.refresh()
	-- hidden by a click or a menu, or still waiting: left as it is
	if not popup or not popup:isVisible() then
		return
	end

	local text, title = content()

	if not text then
		return M.hide()
	end

	local now = ( title or '' ) .. '\n' .. text

	if now ~= written then
		written = now
		popup:update( text, { title = title or false })
	end
end


--- Give a meter a tooltip.
--
-- @param (string) name Meter
-- @param (string|function) value Text, or a function that returns the text and,
--   optionally, the title. No text, no tooltip
-- @param (function) [action] Click on the meter, the tooltip leaves before it
function M.bind( name, value, action )
	local target = meter( name )

	local write = type( value ) == 'function' and value or function()
		return value
	end

	target:event( 'over', function()
		M.hide()

		local text, title = write()

		if not text then
			return
		end

		local options = { title = title or false }

		for key, option in pairs( BASE ) do
			options[ key ] = option
		end

		popup, owner, content = tooltip( text, options ), name, write
		written = ( title or '' ) .. '\n' .. text
	end )

	-- the next meter may be entered before this one is left
	target:event( 'leave', function()
		if owner == name then
			M.hide()
		end
	end )

	if action then
		target:event( 'leftup', function( self, event )
			M.hide()
			action( self, event )
		end )
	end

	target:update()
end


return M
