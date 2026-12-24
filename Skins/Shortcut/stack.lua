
--- Folder tile that opens the files of the folder as a stack.
-- The stack is another skin, in the `Stack` folder. The tile passes it where it
-- is on the screen through the `request` section of its depot.
--
-- @author F4Jonatas
-- @license GPL v2.0 License

local lfs       = require( 'lfs' )
local depot     = require( 'depot' )
local meter     = require( 'meter' )
local animate   = require( 'meter.animate' )
local tools     = require( 'tools' )
local glass     = require( 'glass' )
local popupmenu = require( 'menu.popupmenu' )
local stylemenu = require( 'stylemenu' )
local folder    = require( 'folder' )


local settings = depot()
local dp       = depot( 'stack' )
local request  = depot( 'request' )
local body     = meter( 'body' )
local useGlass = settings:get( 'glass', true )
local path     = dp:get( 'path', rain:var( 'SKINSPATH' ))
local stack    = rain:var( 'CURRENTCONFIG' ) .. '\\Stack'

-- Whether the stack was open when the button went down
local wasOpen = false

local iconSize = 32 * ( tonumber( rain:var( '#SCALE#' )) or 1 )
local opening  = 0      -- of the folder: 0 closed, 1 open
local motion            -- animation of the folder

local stackOpen = false
local sentFocus         -- last focus state told to the stack



--- Draw the folder with the current opening.
local function drawFolder()
	folder.draw( 'folder', opening, iconSize )
	rain:bang( '!updateMeter', 'folder' )
	rain:bang( '!redraw' )
end



local animated = {
	opening = function( _, value )
		opening = tonumber( value )
		drawFolder()
	end,
	update = function() end
}


if useGlass then
	glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })
end



--- Show the name of the folder.
local function redraw()
	local name = path and ( path:match( '([^\\/]+)[\\/]*$' ) or path ) or 'No folder'

	meter( 'text' ):text( name ):update()
	rain:bang( '!redraw' )
end



local function closeStack()
	if rain:getSkin( stack ) then
		rain:bang( '!commandMeasure', 'lua', 'close()', stack )
	end
end



local function openStack()
	local rect = rain:getRect()

	if not rect then
		return
	end

	request:set( 'x', rect.x )
	request:set( 'y', rect.y )
	request:set( 'w', rect.w )
	request:set( 'h', rect.h )
	request:set( 'open', true )

	rain:bang( '!activateConfig', stack, 'skin.ini' )
end



--- Choose the folder of the stack. Cancelling keeps the current one.
local function selectFolder()
	closeStack()

	local folder = lfs.selectFolder( 'Please select a folder for the Stack Skin.' )

	if folder then
		path = folder
		dp:set( 'path', path )
		redraw()
	end
end



--- Menu of the tile, opened with the right button.
local function openMenu()
	closeStack()

	-- Takes effect the next time the stack opens
	local styles = stylemenu.build( stylemenu.value( dp:get( 'view' )), function( value )
		dp:set( 'view', value )
	end )

	local menu = popupmenu( rain.hwnd )
		:sub( styles, 'Stack Style' )
		:add( '---' )
		:add( 'Select Folder', selectFolder )

	if path then
		menu:add( 'Open Folder', function() rain:bang( '["' .. path .. '"]' ) end )
		menu:add( 'Folder Context Menu', function() tools.contextMenu( rain.hwnd, path ) end )
	end

	menu:add( '---' )
		:add( 'Rainmeter Menu', function() rain:bang( '!skinMenu' ) end )
		:show()
end



-- Skin meter events
body:event( 'over leave leftdown leftup rightup', function( self, event )
	if event.type == 'over' then
		body:lgradient( 90, '0% 179, 204, 255, 100', '100% 199, 221, 255, 80' )
		if not useGlass then
			body:strokecolor( 227, 242, 252, 127.5 )
		end


	elseif event.type == 'leave' then
		body:fill( 0, 0, 0, 130 )
		if not useGlass then
			body:strokecolor( 0, 0, 0, 1 )
		end


	-- The stack closes itself when it loses the focus, which happens before the
	-- button is released, so its state is read here
	elseif event.type == 'leftdown' then
		wasOpen = rain:getSkin( stack ) ~= nil
		body:lgradient( 90, '0% 172, 209, 242, 180', '100% 198, 229, 247, 180' )


	elseif event.type == 'leftup' then
		if wasOpen then
			closeStack()

		elseif path then
			openStack()

		else
			selectFolder()
		end


	elseif event.type == 'rightup' then
		openMenu()
	end

	body:update()
	rain:bang( '!redraw' )
end )



--- Read the folder again, after the panel changed it.
function reload()
	path = dp:get( 'path' )
	redraw()
end



--- Open or close the folder of the tile. Called by the panel.
function setOpen( state )
	local from = opening

	stackOpen, sentFocus = state, nil

	if motion then
		motion:cancel()
	end

	motion = animate( animated, 0.3, 'inOutCubic' )
		:from({ opening = from })
		:to({ opening = state and 1 or 0 })
		:restart()
end



function rain:init()
	if not path then
		selectFolder()
	end

	redraw()
	drawFolder()
end



function rain:update( au, dt )
	animate.updateAll( math.min( dt, 0.04 ))

	-- The stack does not take the focus when it opens, it stays in the tile
	if stackOpen then
		local focus = rain:isFocused()

		if focus ~= sentFocus then
			sentFocus = focus
			rain:bang( '!commandMeasure', 'lua', 'tileFocus(' .. tostring( focus ) .. ')', stack )
		end
	end
end



drawFolder()
