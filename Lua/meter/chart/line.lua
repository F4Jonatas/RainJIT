--- Line chart extension.
-- Provides a **builder-style API** for constructing and updating
-- animated line charts using Rainmeter **Shape meters** as the
-- rendering backend.
--
-- This module does not draw directly with Rainmeter primitives — it
-- generates and updates one or more `path`/`polyline` shapes (via the
-- `meter.shape` submodule) representing each data series, recalculating
-- point coordinates whenever new data is pushed.
--
-- Each series may optionally have:
--   a stroke line (the visible line of the chart)
--   a filled background (area under the line)
--   custom dash patterns and caps for the stroke
--   visible points, with their own radius, color and border
--
-- An optional Y-axis reference bar can also be generated automatically, and an
-- optional grid behind the series (`grid = true`, or a table with `color`,
-- `lineWidth`, `x = { stepSize = 4 }` and `y = { count = 5 }`).
--
-- The scale goes from zero to the largest value, unless `options.min` or
-- `options.max` say otherwise. `chart:setData()` replaces all the values, and
-- `chart:indexAt()` finds the point under a position.
--
-- The module keeps a fixed-size rolling window of data points per series
-- (`options.points`), discarding the oldest value whenever a new one is
-- added beyond that limit — making it suitable for live/streaming charts
-- (e.g. CPU usage, network throughput).
--
-- Typical usage example:
--
-- @usage
-- local shape = require("meter")
-- local chartLine = require("chart.line")
--
-- local chart = chartLine({
--   meter         = meter("graph"),
--   points        = 30,
--   width         = 200,
--   height        = 100,
--   paddingTop    = 10,
--   paddingBottom = 10,
--   paddingLeft   = 10,
--   paddingRight  = 10,
--   yAxis         = true,
--   series = {
--     {
--       strokecolor  = "0, 255, 0, 255",
--       strokewidth  = 2,
--       fill         = "0, 255, 0, 60",
--       points       = { radius = 3, border = { width = 1, color = "255,255,255" } },
--       data         = { 10, 20, 15, 30 }
--     }
--   }
-- })
--
-- Pushing new values and redrawing the chart:
--
-- @usage
-- chart:addPoint( { 42 } ) -- one value per series, in order
--
-- Updating without triggering an automatic redraw:
--
-- @usage
-- chart:addPoint( { 42 }, false )
-- chart:update()
--
-- @submodule chart.line
-- @release 0.1.0
-- @author F4Jonatas
-- @license GPL v2.0 License
-- @see https://docs.rainmeter.net/manual/meters/shape/


require( 'math.utils' )

local utils = require( 'meter.utils' )

local M = {}
M.__index = M



-- Lowest position of a point. `inset` is the room the visible points need, or `0`.
local function baseline( self )
	return self.height - ( self.paddingTop + self.paddingBottom ) - self.inset
end



local function calcY( value, min, max, height, self )
	local bottom = baseline( self )

	if max <= min then
		return bottom
	end

	local y = bottom - (( value - min ) / ( max - min ) * ( bottom - self.inset ))
	return math.min( height, math.max( self.inset > 0 and self.inset or self.lineWidth, y ))
end



-- Normalize the `points` field of a series. `nil` when its points are not drawn.
local function pointStyle( style )
	if not style then
		return nil
	end

	local options = type( style ) == 'table' and style or {}
	local border  = options.border

	return {
		radius = options.radius or 3,
		color  = options.color,
		border = border and {
			width = border.width or 1,
			color = border.color or '255,255,255'
		}
	}
end



-- Path with a circle of `radius` on each point, or a ring when `hole` is the
-- radius of its empty middle. The lines joining a circle to the next are walked
-- back at the end, so they cover no area.
local function circles( coords, radius, hole )
	local arc   = ','.. radius ..','.. radius
	local lefts = {}
	local path  = {}

	for index = 1, #coords, 2 do
		local x, y  = coords[ index ], coords[ index + 1 ]
		local left  = ( x - radius ) ..','.. y
		local right = ( x + radius ) ..','.. y

		path[ #path + 1 ] = ( index == 1 and 'M ' or 'L ' ) .. left
		path[ #path + 1 ] = 'A '.. right .. arc
		path[ #path + 1 ] = 'A '.. left .. arc
		lefts[ #lefts + 1 ] = left

		-- a second circle inside the first one empties it: `Path` is even-odd
		if hole and hole > 0 then
			local edge = ( x - hole ) ..','.. y
			local size = ','.. hole ..','.. hole

			path[ #path + 1 ] = 'L '.. edge
			path[ #path + 1 ] = 'A '.. ( x + hole ) ..','.. y .. size
			path[ #path + 1 ] = 'A '.. edge .. size
			path[ #path + 1 ] = 'L '.. left
		end
	end

	for index = #lefts - 1, 1, -1 do
		path[ #path + 1 ] = 'L '.. lefts[ index ]
	end

	return table.concat( path, ' ' )
end



-- Size in pixels aimed for each cell of the automatic grid.
local GRID_CELL = 25



-- Normalize the `grid` option. `nil` when the chart has no grid.
local function gridStyle( grid )
	if not grid then
		return nil
	end

	local options = type( grid ) == 'table' and grid or {}

	return {
		color     = options.color     or '255,255,255,30',
		lineWidth = options.lineWidth or 1,
		x         = options.x,
		y         = options.y
	}
end



-- Draw the grid on one shape. A path has a single starting point, so the way
-- from a line to the next one has no stroke.
local function drawGrid( self, style )
	local first  = self.paddingLeft + self.shift
	local last   = first + (( self.points - 1 ) * self.spacing )
	local top    = calcY( 1, 0, 1, self.height, self )
	local bottom = baseline( self )
	local path   = {}

	-- a line of odd width is sharp on the middle of a pixel
	local function sharp( value )
		return math.floor( value ) + ( style.lineWidth % 2 ) / 2
	end

	local function segment( x1, y1, x2, y2 )
		path[ #path + 1 ] = 'M '.. x1 ..','.. y1 ..' L '.. x2 ..','.. y2 ..' Z'
	end


	-- horizontal lines divide the scale in equal parts
	if style.y ~= false then
		local count = type( style.y ) == 'table' and style.y.count
			or math.max( 2, math.floor(( bottom - self.inset ) / GRID_CELL + 0.5 ) + 1 )

		for index = 0, count - 1 do
			local y = sharp( calcY( index / math.max( count - 1, 1 ), 0, 1, self.height, self ))
			segment( first, y, last, y )
		end
	end


	-- vertical lines fall on points, counted from the newest one
	if style.x ~= false then
		local step = type( style.x ) == 'table' and style.x.stepSize
			or math.ceil( GRID_CELL / self.spacing )

		for index = self.points - 1, 0, -math.max( 1, step ) do
			local x = sharp( first + ( index * self.spacing ))
			segment( x, top, x, bottom )
		end
	end


	if #path == 0 then
		if not self._grid then
			return
		end

		path[1] = '0,0 L 0,0'
	end


	self._grid = self._grid or self.shape:add()

	self._grid
		:strokewidth( style.lineWidth )
		:strokecolor( style.color )
		-- `Z` walks each line back, and a miter join there would overshoot it
		:strokelinejoin( 'bevel' )
		:fill( '0,0,0,0' )
		:path( table.concat( path, ' ' ))
end



-- Draw the points of a series, all on one shape. A border is a second shape
-- over it, with a ring centered on the radius of each point.
local function drawPoints( self, serie, coords )
	local style  = serie._point
	local border = style.border
	local half   = border and border.width / 2 or 0

	if not serie._marker then
		serie._marker = self.shape:add():fill( style.color or serie.strokecolor or '0,0,0' )

		if border then
			serie._outline = self.shape:add():fill( border.color )
		end
	end


	local path = circles( coords, style.radius )

	if path ~= serie._path then
		serie._marker:path( path )
		serie._path = path

		if serie._outline then
			serie._outline:path( circles( coords, style.radius + half, style.radius - half ))
		end
	end
end







-- Erase the shapes of a series left without values.
local function clear( serie )
	if not serie._drawn then
		return
	end

	local nothing = { 0, 0, 0, 0 }

	if serie._stroke then
		serie._stroke:polyline( nothing )
	end

	if serie._fill then
		serie._fill:polyline( nothing )
	end

	if serie._marker then
		serie._marker:path( '0,0 L 0,0' )
		serie._path = nil

		if serie._outline then
			serie._outline:path( '0,0 L 0,0' )
		end
	end

	serie._drawn = false
end



-- Number of points of the longest series.
local function longest( self )
	local count = 0

	for _, serie in ipairs( self.series ) do
		count = math.max( count, #serie.data )
	end

	return count
end



-- @return max value of series data
function M:addPoint( points, update )
	if not self.shape then
		return 0
	end

	for index, value in ipairs( points ) do
		local serie = self.series[ index ]

		if serie then
			table.insert( serie.data, value )

			if #serie.data > self.points then
				table.remove( serie.data, 1 )
			end
		end
	end

	if update ~= false then
		return self:update()
	end

	return 0
end



-- @return max value of series data
function M:update()
	if not self.shape then
		return 0
	end

	local lastX
	local min = self.min or 0
	local max = self.max

	if not max then
		max = self.lineWidth

		for _, serie in ipairs( self.series ) do
			max = math.max( math.maximo( serie.data ) or 0, max )
		end
	end


	-- points are drawn after every line, so their shapes are created on top
	local marked = {}

	for _, serie in ipairs( self.series ) do
		local points = {}

		for index, value in ipairs( serie.data ) do
			local x = self.paddingLeft + self.shift + (( index - 1 ) * self.spacing )
			local y = calcY( value, min, max, self.height, self )
			lastX = x

			table.insert( points, x )
			table.insert( points, y )
		end


		if serie._fill and #points > 0 then
			local bgPath = {
				self.paddingLeft + self.shift,
				baseline( self )
			}

			for index, value in ipairs( points ) do
				table.insert( bgPath, value )
			end

			table.insert( bgPath, lastX )
			table.insert( bgPath, bgPath[2] )

			serie._fill:polyline( bgPath )
		end


		if serie._stroke and #points > 0 then
			serie._stroke:polyline( points )
		end


		if serie._point and #points > 0 then
			marked[ #marked + 1 ] = { serie, points }
		end


		if #points == 0 then
			clear( serie )

		else
			serie._drawn = true
		end
	end

	for _, item in ipairs( marked ) do
		drawPoints( self, item[1], item[2] )
	end

	self.shape:update()
	return max
end



--- Replace the values of every series, which may change how many points the
-- chart holds. The values spread up to the right edge, and the grid is drawn
-- again with the current `chart.grid`, `chart.min` and `chart.max`.
--
-- @param (table) list - One table of values for each series, in order. An empty
--   table, or none, hides the series
-- @return (number) Top of the scale
--
-- @usage
-- chart.min, chart.max = 80, 140
-- chart:setData({ { 100, 104, 131 }, { 100, 96, 92 } })
function M:setData( list )
	if not self.shape then
		return 0
	end

	for index, serie in ipairs( self.series ) do
		local data = {}

		for position, value in ipairs( list[ index ] or {} ) do
			data[ position ] = value
		end

		serie.data = data
	end


	local count = longest( self )

	-- without values the grid keeps the number of points it had
	if count > 0 then
		self.points = count
	end

	if not self.fixedSpacing then
		local usable = self.width - self.paddingLeft - self.paddingRight - self.shift
			- math.max( 0, self.inset - self.paddingRight )

		self.spacing = usable / math.max( self.points - 1, 1 )
	end


	if self.grid then
		drawGrid( self, gridStyle( self.grid ))
	end

	return self:update()
end



--- Find the point nearest to a horizontal position.
--
-- @param (number) x - Position from the left of the meter
-- @return (number|nil) Index of the point, from 1. `nil` without values
-- @return (number) Position of that point, from the left of the meter
--
-- @usage local index, pointX = chart:indexAt( mouseX - meterX )
function M:indexAt( x )
	local count = longest( self )

	if count == 0 then
		return nil
	end

	local first = self.paddingLeft + self.shift
	local index = math.floor(( x - first ) / self.spacing + 0.5 ) + 1
	index = math.max( 1, math.min( count, index ))

	return index, first + (( index - 1 ) * self.spacing )
end





return setmetatable( {}, {
	__call = function( _, options )
		-- only Shape meters can draw the chart
		if not ( options.meter and options.meter.add ) then
			utils.warn( 'chart.line ignored: options.meter must be a Shape meter' )
			return setmetatable({ series = {} }, M )
		end

		local meta = {
			shape         = options.meter,
			points        = options.points        or 10,
			paddingTop    = options.paddingTop    or 0,
			paddingBottom = options.paddingBottom or 0,
			paddingLeft   = options.paddingLeft   or 0,
			paddingRight  = options.paddingRight  or 0,
			height        = options.height,
			width         = options.width, -- and ( options.width - options.paddingRight ) or 0
			lineWidth     = 2,
			min           = options.min,
			max           = options.max,
			grid          = options.grid,
			fixedSpacing  = options.spacing ~= nil
		}

		meta.series = options.series or {}

		-- room for the biggest point, so none is cut at the edges of the chart
		meta.inset = 0

		for _, serie in ipairs( meta.series ) do
			serie._point = pointStyle( serie.points )

			if serie._point then
				local border = serie._point.border and serie._point.border.width / 2 or 0
				meta.inset = math.max( meta.inset, serie._point.radius + border )
			end
		end

		meta.shift   = math.max( 0, meta.inset - meta.paddingLeft )
		meta.spacing = options.spacing or (( meta.width - meta.paddingLeft - meta.paddingRight - meta.shift ) / math.max( meta.points, 1 ))

		-- Cada prorpriedade line deve conter uma propriedade de data, que será um array de números
		-- Caso esteja faltando número no array ele adiciona.
		for _, serie in ipairs( meta.series ) do
			serie.data = serie.data or { 0 } -- fallback

			for index, array in ipairs( serie.data ) do
				for i = 1, ( meta.points - #serie.data ) do
					table.insert( serie.data, 0 )
				end
			end
		end


		-- the grid is the first shape, so everything else is drawn over it
		local grid = gridStyle( meta.grid )

		if grid then
			drawGrid( meta, grid )
		end


		-- Cria a barra yAxis
		if options.yAxis ~= false then
			local padding = ( meta.paddingTop + meta.paddingBottom )
			meta._yAxis = meta.shape:add()
				:strokecolor( 255, 255, 255, 200 )
				:strokewidth( meta.lineWidth )
				:path(('%d,%d | L %d,%d | L %d,%d | L %d,%d'):format(
					meta.width - meta.lineWidth - ( meta.paddingRight - meta.lineWidth ), 0,
					meta.width - meta.lineWidth - 6, 0,
					meta.width - meta.lineWidth - 6, meta.height - padding,
					meta.width - meta.lineWidth - ( meta.paddingRight - meta.lineWidth ), meta.height - padding
				))
				:update()
		end


		for _, line in ipairs( meta.series ) do
			local stroke     = false
			local background = false

			if line.strokewidth ~= false then
				-- a new shape starts with no stroke, so the width is always set
				stroke = meta.shape:add()
					:strokewidth( line.strokewidth or 1 )

				if line.strokecolor then
					stroke:strokecolor( line.strokecolor )
				end

				if line.strokedashes then
					stroke:strokedashes( line.strokedashes[1], line.strokedashes[2] )
				end

				if line.strokedashcap then
					stroke:strokedashcap( line.strokedashcap )
				end
			end


			if line.fill then
				background = meta.shape:add()
					:fill( line.fill )
			end

			line._stroke = stroke
			line._fill   = background
		end


		local class = setmetatable( meta, M )
		class:update()

		return class
	end
})
