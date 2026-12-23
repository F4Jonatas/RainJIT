--- Stacked bar chart extension.
-- Draws one horizontal bar split into proportional segments on a Rainmeter
-- **Shape meter**, such as a storage usage bar.
--
-- By default the segments fill the whole bar (a *100% stacked bar*). Give a
-- `total` larger than the sum of the values and the rest stays empty, as in a
-- disk usage bar.
--
-- Each segment uses two shapes (color and stripes), created after the shapes
-- the meter already has. Labels and legends are left to the skin: `items()`
-- returns everything needed to write them.
--
-- @usage
-- local meter = require( 'meter' )
-- local stacked = require( 'meter.chart.stacked' )
--
-- local chart = stacked({
--   meter  = meter( 'bar' ),
--   width  = 200,
--   height = 36,
--   radius = 8,
--   limit  = 3,
--   data   = {
--     { label = 'Videos',    value = 5400, color = '255,122,48' },
--     { label = 'Images',    value = 2100, color = '52,130,255' },
--     { label = 'Documents', value = 900,  color = '255,204,77' },
--     { label = 'Audio',     value = 300 },
--     { label = 'Fonts',     value = 40 }
--   }
-- })
--
-- -- New values, redrawn at once
-- chart:set({ { label = 'Videos', value = 10 }, { label = 'Images', value = 30 } })
--
-- -- Legend
-- for index, item in ipairs( chart:items() ) do
--   print( item.label, item.percent, item.color )
-- end
--
-- @submodule chart.stacked
-- @release 0.1.0
-- @author F4Jonatas
-- @license GPL v2.0 License
-- @see https://docs.rainmeter.net/manual/meters/shape/


local utils = require( 'meter.utils' )

local M = {}
M.__index = M


-- Colors of the items that have none, by position
local PALETTE = { '255,122,48', '52,130,255', '255,204,77', '80,200,120', '170,110,230', '255,90,120' }

local OTHERS_COLOR = '130,130,130'

local TRACK_COLOR = '255,255,255,25'

local STRIPES = { width = 3, spacing = 4, angle = 45, color = '255,255,255,45' }

-- Straight segments used to draw each rounded corner
local CORNER_STEPS = 6



--- Convex outline of a rounded rectangle, clockwise.
--
-- @param (number) left
-- @param (number) top
-- @param (number) width
-- @param (number) height
-- @param (number) radius - Corner radius, limited to half of the smallest side.
-- @return (table) List of `{ x, y }`.
local function outline( left, top, width, height, radius )
	local right, bottom = left + width, top + height
	radius = math.max( 0, math.min( radius, width / 2, height / 2 ))

	if radius == 0 then
		return { { left, top }, { right, top }, { right, bottom }, { left, bottom } }
	end

	local corners = {
		{ right - radius, top    + radius, -90 },
		{ right - radius, bottom - radius,   0 },
		{ left  + radius, bottom - radius,  90 },
		{ left  + radius, top    + radius, 180 }
	}
	local points = {}

	for _, corner in ipairs( corners ) do
		for step = 0, CORNER_STEPS do
			local angle = math.rad( corner[3] + step * 90 / CORNER_STEPS )
			points[ #points + 1 ] = { corner[1] + radius * math.cos( angle ), corner[2] + radius * math.sin( angle ) }
		end
	end

	return points
end



--- Part of a convex polygon where `a * x + b * y <= c` (Sutherland-Hodgman).
--
-- @param (table) polygon - List of `{ x, y }`.
-- @param (number) a
-- @param (number) b
-- @param (number) c
-- @return (table) Clipped polygon, empty when nothing is left.
local function clip( polygon, a, b, c )
	local result = {}

	for index = 1, #polygon do
		local p, q = polygon[ index ], polygon[ index % #polygon + 1 ]
		local dp = a * p[1] + b * p[2] - c
		local dq = a * q[1] + b * q[2] - c

		if dp <= 0 then
			result[ #result + 1 ] = p
		end

		if ( dp < 0 and dq > 0 ) or ( dp > 0 and dq < 0 ) then
			local t = dp / ( dp - dq )
			result[ #result + 1 ] = { p[1] + ( q[1] - p[1] ) * t, p[2] + ( q[2] - p[2] ) * t }
		end
	end

	return result
end



--- Append a point to a flat coordinate list, with two decimals.
local function push( list, point )
	list[ #list + 1 ] = math.floor( point[1] * 100 + 0.5 ) / 100
	list[ #list + 1 ] = math.floor( point[2] * 100 + 0.5 ) / 100
end



--- Stripes of a polygon as a single path.
-- A Rainmeter path has one figure, so every stripe is reached from a common
-- point and left by the same line, which encloses no area.
--
-- @param (table) polygon - Area to fill.
-- @param (table) style - `width`, `spacing` and `angle`.
-- @return (table) Flat coordinate list, empty when there is no stripe.
local function stripePath( polygon, style )
	local angle  = math.rad( style.angle )
	local nx, ny = math.sin( angle ), math.cos( angle )
	local period = style.width + style.spacing
	local low, high = math.huge, -math.huge

	for _, point in ipairs( polygon ) do
		local value = nx * point[1] + ny * point[2]
		low  = math.min( low, value )
		high = math.max( high, value )
	end

	local path = {}

	if period <= 0 or low > high then
		return path
	end

	local anchor

	-- The phase starts at the meter origin, so stripes line up across segments
	for start = math.floor( low / period ) * period, high, period do
		local band = clip( clip( polygon, -nx, -ny, -start ), nx, ny, start + style.width )

		if #band > 2 then
			if not anchor then
				anchor = band[1]
				push( path, anchor )
			end

			for _, point in ipairs( band ) do
				push( path, point )
			end

			push( path, band[1] )
			push( path, anchor )
		end
	end

	return path
end



--- Merge user stripe options with the defaults.
--
-- @param (boolean|table|nil) value
-- @return (table|nil) `nil` when stripes are off.
local function stripeStyle( value )
	if not value then
		return nil
	end

	local style = {}

	for key, default in pairs( STRIPES ) do
		style[ key ] = type( value ) == 'table' and value[ key ] or default
	end

	return style
end



--- Items to draw: positive values, sorted and limited as configured.
local function collect( self )
	local items = {}

	for index, entry in ipairs( self.data ) do
		local value = tonumber( entry.value ) or 0

		if value > 0 then
			items[ #items + 1 ] = {
				label   = entry.label,
				value   = value,
				color   = entry.color,
				stripes = entry.stripes,
				order   = index
			}
		end
	end

	local function larger( a, b )
		if a.value == b.value then
			return a.order < b.order
		end

		return a.value > b.value
	end

	local rest = 0

	if self.limit and #items > self.limit then
		local ranked = { unpack( items ) }
		table.sort( ranked, larger )

		local kept = {}
		for index, item in ipairs( ranked ) do
			if index <= self.limit then
				kept[ item ] = true
			else
				rest = rest + item.value
			end
		end

		local filtered = {}
		for _, item in ipairs( items ) do
			if kept[ item ] then
				filtered[ #filtered + 1 ] = item
			end
		end

		items = filtered
	end

	if self.sort then
		table.sort( items, larger )
	end

	for index, item in ipairs( items ) do
		item.color = item.color or PALETTE[ ( index - 1 ) % #PALETTE + 1 ]
		item.order = nil
	end

	-- "Others" is always the last one
	if rest > 0 then
		items[ #items + 1 ] = {
			label = self.others.label or 'Others',
			value = rest,
			color = self.others.color or OTHERS_COLOR
		}
	end

	return items
end



--- Set the position, width and percent of every item.
local function measure( self, items )
	local sum = 0

	for _, item in ipairs( items ) do
		sum = sum + item.value
	end

	local total = math.max( tonumber( self._total ) or 0, sum )

	if total <= 0 then
		return
	end

	local available = self.width - self.gap * math.max( 0, #items - 1 )
	local used, flexible = 0, 0

	for _, item in ipairs( items ) do
		item.percent = item.value / total * 100
		item.width   = math.max( self.minWidth, item.value / total * available )
		used         = used + item.width
		flexible     = flexible + item.width - self.minWidth
	end

	-- Space taken by the minimum width comes out of the larger segments
	local excess = used - available
	local x      = self.x

	for _, item in ipairs( items ) do
		if excess > 0 and flexible > 0 then
			item.width = item.width - excess * ( item.width - self.minWidth ) / flexible
		end

		item.x = x
		x = x + item.width + self.gap
	end
end



--- Shapes of a segment, created on first use.
local function slot( self, index )
	local segment = self._segments[ index ]

	if not segment then
		segment = { fill = self.shape:add() }
		segment.fill:strokewidth( 0 )
		segment.stripes = self.shape:add()
		segment.stripes:strokewidth( 0 )
		self._segments[ index ] = segment
	end

	return segment
end



--- Draw a polygon, or nothing when it has no area.
local function paint( shape, coordinates, color )
	if #coordinates < 6 then
		coordinates = { 0, 0, 0, 0 }
		color = '0,0,0,0'
	end

	shape:polygon( coordinates )
	shape:fill( color )
end



--- Replace the values and redraw.
--
-- @param (table) data - List of `{ label, value, color, stripes }`.
-- @param (boolean) [update=true] - `false` to only store the values.
-- @return (table) Chart instance.
--
-- @usage chart:set({ { label = 'Videos', value = 30 }, { label = 'Images', value = 70 } })
function M:set( data, update )
	self.data = data or {}

	if update ~= false then
		self:update()
	end

	return self
end



--- Get or set the value that fills the whole bar.
--
-- @param (number|boolean) [value] - `false` makes the sum of the items fill the
--   bar again. Omit to read.
-- @return (number|table) Current value when read, else the chart instance.
--
-- @usage
-- -- the folder against the capacity of the disk
-- chart:total( capacity )
-- chart:update()
function M:total( value )
	if value == nil then
		return self._total
	end

	self._total = value or nil
	return self
end



--- Redraw the bar with the current values.
--
-- @return (table) Items drawn, as returned by `items()`.
--
-- @usage chart:update()
function M:update()
	if not self.shape then
		return {}
	end

	local items = collect( self )
	measure( self, items )
	self._items = items

	local track = outline( self.x, self.y, self.width, self.height, self.radius )

	for index = 1, math.max( #items, #self._segments ) do
		local item    = items[ index ]
		local segment = slot( self, index )
		local fill, stripes = {}, {}
		local style

		if item and item.width then
			local area

			if self.segmentRadius > 0 then
				area = outline( item.x, self.y, item.width, self.height, self.segmentRadius )
			else
				area = clip( clip( track, -1, 0, -item.x ), 1, 0, item.x + item.width )
			end

			for _, point in ipairs( area ) do
				push( fill, point )
			end

			if item.stripes == nil then
				style = self.stripes
			else
				style = stripeStyle( item.stripes )
			end

			if style then
				stripes = stripePath( area, style )
			end
		end

		paint( segment.fill, fill, item and item.color or '0,0,0,0' )
		paint( segment.stripes, stripes, style and style.color or '0,0,0,0' )
	end

	self.shape:update()
	return items
end



--- Items of the last drawing, in the order of the bar.
-- Each one has `label`, `value`, `percent` (of the whole bar), `color`, `x`
-- and `width`.
--
-- @return (table)
--
-- @usage
-- for index, item in ipairs( chart:items() ) do
--   meter( 'legend' .. index ):text( item.label ):update()
-- end
function M:items()
	return self._items or {}
end



--- Item under a horizontal position, for tooltips and clicks.
--
-- @param (number) x - Position inside the meter.
-- @return (table|nil) Item, or `nil` over a gap or the empty part.
--
-- @usage
-- meter( 'bar' ):event( 'over', function( self, event )
--   local item = chart:segmentAt( event.cursor.left )
--   if item then self:option( 'toolTipText', item.label ) end
-- end )
function M:segmentAt( x )
	for _, item in ipairs( self:items() ) do
		if item.x and x >= item.x and x < item.x + item.width then
			return item
		end
	end

	return nil
end



return setmetatable( {}, {
	--- Create a chart and draw it.
	--
	-- @param (table) options
	-- @param (table) options.meter - Shape meter, from `meter( name )`.
	-- @param (number) options.width - Length of the bar.
	-- @param (number) [options.height=12]
	-- @param (number) [options.x=0] - Position inside the meter.
	-- @param (number) [options.y=0]
	-- @param (number) [options.radius=4] - Corners of the whole bar.
	-- @param (number) [options.segmentRadius=0] - Corners of each segment.
	-- @param (number) [options.gap=2] - Space between segments.
	-- @param (number) [options.minWidth=2] - Smallest visible segment.
	-- @param (table) [options.data] - List of `{ label, value, color, stripes }`.
	--   `color` also accepts a gradient, as in `shape:fill()`.
	-- @param (number) [options.total] - Value of the whole bar. Default: the sum.
	-- @param (boolean) [options.sort=false] - Largest first.
	-- @param (number) [options.limit] - Items kept; the smaller ones become one.
	-- @param (table) [options.others] - `label` and `color` of that item.
	-- @param (string|boolean) [options.track] - Background color, `false` for none.
	-- @param (boolean|table) [options.stripes=false] - `true`, or a table with
	--   `width`, `spacing`, `angle` and `color`. An item may override it.
	-- @return (table) Chart instance.
	__call = function( _, options )
		-- only Shape meters can draw the chart
		if not ( options.meter and options.meter.add ) then
			utils.warn( 'chart.stacked ignored: options.meter must be a Shape meter' )
			return setmetatable({ data = {}, _segments = {} }, M )
		end

		local class = setmetatable({
			shape         = options.meter,
			x             = options.x             or 0,
			y             = options.y             or 0,
			width         = options.width         or 100,
			height        = options.height        or 12,
			radius        = options.radius        or 4,
			segmentRadius = options.segmentRadius or 0,
			gap           = options.gap           or 2,
			minWidth      = options.minWidth      or 2,
			data          = options.data          or {},
			sort          = options.sort          or false,
			limit         = options.limit,
			others        = options.others        or {},
			stripes       = stripeStyle( options.stripes ),
			_total        = options.total,
			_segments     = {}
		}, M )

		-- The track is added first, so the segments are drawn over it
		if options.track ~= false then
			local coordinates = {}

			for _, point in ipairs( outline( class.x, class.y, class.width, class.height, class.radius )) do
				push( coordinates, point )
			end

			local track = class.shape:add()
			track:strokewidth( 0 )
			paint( track, coordinates, options.track or TRACK_COLOR )
		end

		class:update()
		return class
	end
})
