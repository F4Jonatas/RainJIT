
--- Folder storage widget.
-- Shows how much a folder takes of its disk, with a stacked bar of the file
-- types that use the most space.
--
-- @author F4Jonatas
-- @license GPL v2.0 License

local lfs     = require( 'lfs' )
local depot   = require( 'depot' )
local meter   = require( 'meter' )
local stacked = require( 'meter.chart.stacked' )
-- local hotkey = require( 'hotkey' )
local tools   = require( 'tools' )
local glass   = require( 'glass' )
local fGroup  = require( 'lua.fGroup' )

-- `lfs.stats` scans on another thread. Older builds of the plugin don't have it
local scanner = lfs.stats and lfs or require( 'fallback' )


-- Colors of the largest types, then of everything else
local COLORS = { '255,122,48', '52,130,255', '255,204,77' }
local OTHERS = '110,110,110'

-- Group names that don't read well by only removing the underscore
local LABELS = { three_d = '3D', gis = 'GIS', cad = 'CAD' }


local dp       = depot()
local body     = meter( 'body' )
local useGlass = dp:get( 'glass', true )
local path     = dp:get( 'path' )

local chart, disk, job


if useGlass then
	glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })
end



--- Text of a size in bytes, such as `12.4 GB`.
local function formatSize( bytes )
	local units = { 'B', 'KB', 'MB', 'GB', 'TB', 'PB' }
	local index = 1

	while bytes >= 1024 and index < #units do
		bytes = bytes / 1024
		index = index + 1
	end

	local text = string.format( bytes < 100 and '%.1f' or '%.0f', bytes )
	return ( text:gsub( '%.0$', '' )) .. ' ' .. units[ index ]
end



local function groupLabel( name )
	local text = LABELS[ name ] or name:gsub( '_', ' ' )
	return text:sub( 1, 1 ):upper() .. text:sub( 2 )
end



local function setText( name, text )
	meter( name ):text( text ):update()
end



--- Largest types of the folder, followed by the rest as a single item.
local function largest( info )
	local list = {}

	for name, group in pairs( info.groups ) do
		if name ~= 'unknown' and group.size > 0 then
			list[ #list + 1 ] = { label = groupLabel( name ), value = group.size }
		end
	end

	table.sort( list, function( a, b )
		return a.value > b.value
	end )

	local items, rest = {}, info.size

	for index = 1, math.min( #COLORS, #list ) do
		local item = list[ index ]
		item.color = COLORS[ index ]
		items[ index ] = item
		rest = rest - item.value
	end

	if rest > 0 then
		items[ #items + 1 ] = { label = 'Others', value = rest, color = OTHERS }
	end

	return items
end



local function showLegend( items )
	local dots = meter( 'dots' )

	for index = 1, #COLORS + 1 do
		local item = items[ index ]
		local text = meter( 'legend' .. index )

		if item then
			text:text( item.label .. ' ' .. formatSize( item.value )):show():update()
		else
			text:hide():update()
		end

		dots:shape( index ):fill( item and item.color or '0,0,0,0' )
	end

	dots:update()
end



--- Write the result of the scan, partial while it runs.
local function show( info )
	local items = largest( info )
	local value = formatSize( info.size )

	if disk then
		value = value .. ' / ' .. formatSize( disk.total )
	end

	setText( 'value', value )
	chart:set( items )
	showLegend( items )

	if not info.done then
		setText( 'status', 'Scanning... ' .. info.files .. ' files' )

	elseif disk and disk.total > 0 then
		local letter = path:match( '^(%a):' )
		local drive  = letter and letter:upper() .. ':' or 'Disk'
		local share  = info.size / disk.total * 100

		setText( 'status', string.format(
			'%s %s used - folder is %.1f%% of the disk',
			drive, formatSize( disk.used ), share
		))

	else
		setText( 'status', info.files .. ' files' )
	end

	rain:bang( '!redraw' )
end



--- Scan the folder again.
function rescan()
	if not ( path and chart ) then
		return
	end

	if job then
		job:cancel()
		job = nil
	end

	disk = scanner.space( path )

	-- painted before the scan, which blocks the skin with the fallback
	setText( 'status', 'Scanning...' )
	rain:bang( '!redraw' )

	local handle, message = scanner.stats( path, { groups = fGroup, hidden = true }, show )

	if handle then
		job = handle
	else
		chart:set({})
		showLegend({})
		setText( 'value', 'Not available' )
		setText( 'status', message )
		rain:bang( '!redraw' )
	end
end



--- Choose the folder of the widget. Cancelling keeps the current one.
function selectFolder()
	local folder = lfs.selectFolder(
		'Please select a folder for the Shortcut Skin.\n\n' ..
		'It will scan all folders and files that aren\'t protected by the system.'
	)

	if folder then
		path = folder
		dp:set( 'path', path )
		rescan()
	end
end



function contextMenu()
	if path then
		tools.contextMenu( rain.hwnd, path )
	end
end



-- Skin meter events
body:event( 'leftdouble', function()
	if path then
		rain:bang( '["' .. path .. '"]' )
	end
end )



-- Meters can be measured and drawn once the skin is loaded
function rain:init()
	local scale = tonumber( rain:var( 'SCALE' )) or 1

	chart = stacked({
		meter   = meter( 'bar' ),
		width   = tonumber( rain:var( 'BARWIDTH' )) or 190 * scale,
		height  = tonumber( rain:var( 'BARHEIGHT' )) or 30 * scale,
		radius  = 8 * scale,
		stripes = true
	})

	showLegend({})

	if path then
		rescan()
	else
		selectFolder()
	end

	if not path then
		setText( 'value', 'No folder' )
		setText( 'status', 'Right-click to select a folder' )
		rain:bang( '!redraw' )
	end
end
