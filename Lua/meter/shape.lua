--- Shape meter extension.
-- Provides a **builder-style API** for constructing and manipulating
-- Rainmeter **Shape meters** programmatically.
--
-- Rainmeter Shape meters normally require complex strings such as:
--   Shape=Rectangle 0,0,100,50 | Fill Color 255,0,0 | StrokeWidth 2
--
-- This submodule exposes a Lua DSL that allows building these shapes
-- through chained method calls, improving readability and maintainability.
--
-- The module is automatically instantiated by the main `meter` factory
-- whenever a meter with `Meter=Shape` is detected.
--
-- Each instance represents a specific shape entry:
--   Shape
--   Shape2
--   Shape3
--
-- The module maintains the shape definition internally and updates the
-- corresponding Rainmeter option via `!SetOption`.
--
-- Typical usage example:
--
-- @usage
-- local meter = require("meter")
-- local shape = meter("Background")
--
-- shape:rectangle(0, 0, 200, 100)
--   :fill(40, 40, 40)
--   :strokecolor(255, 255, 255)
--   :strokewidth(2)
--   :update()
--
-- Multiple shapes can be created using `add()`:
--
-- Supported operations include:
--   geometric primitives (rectangle, ellipse, path, polygon, polyline)
--   stroke configuration (width, color, join, caps)
--   fill configuration (solid colors, gradients, transparency)
--   shape transformations (scale, anchor)
--   gradient definitions
--
-- The API is designed to be **chainable** and integrates with the base
-- `meter` methods such as `update()`, `event()`, and `option()`.
--
-- @submodule meter.shape
-- @release 0.2.5
-- @author F4Jonatas
-- @license GPL v2.0 License
-- @see https://docs.rainmeter.net/manual/meters/shape/


local utils = require( 'meter.utils' )

local M   = {}
M.__index = M


local DRAWS    = 0
local GRADIENT = 0


-- Shape types backed by a path option
local PATH_TYPES = { path = true, path1 = true, polygon = true, polyline = true }



--- Split a shape definition into its `|` separated segments.
-- The first segment is the geometry, the others are modifiers.
--
-- @param (string) content - Shape option value.
-- @return (table) Trimmed, non-empty segments.
local function split( content )
	local parts = {}

	for part in content:gmatch( '[^|]+' ) do
		part = part:match( '^%s*(.-)%s*$' )

		if part ~= '' then
			parts[ #parts + 1 ] = part
		end
	end

	return parts
end



--- Join the segments and write them to the meter.
--
-- @param (table) self - Shape instance.
-- @param (table) parts - Segments of the shape definition.
-- @return (table) Shape instance.
local function save( self, parts )
	self.content = table.concat( parts, '|' )
	self.meter:option( self.name, self.content )
	return self
end



--- Read the value of a modifier.
--
-- @param (table) self - Shape instance.
-- @param (string) name - Modifier keyword (e.g. `"fill"`, `"strokewidth"`).
-- @return (string|nil) Lowercased value after the keyword.
local function getModifier( self, name )
	local parts = split( self.content )

	for index = 2, #parts do
		local value = parts[ index ]:lower():match( '^'.. name ..'%s+(.*)$' )

		if value then
			return value
		end
	end
end



--- Replace or append a modifier, dropping repeated entries.
--
-- @param (table) self - Shape instance.
-- @param (string) name - Modifier keyword.
-- @param (string) segment - Complete segment, including the keyword.
-- @return (table) Shape instance.
local function setModifier( self, name, segment )
	local parts  = split( self.content )
	local result = { parts[1] }
	local done   = false

	for index = 2, #parts do
		if not parts[ index ]:lower():match( '^'.. name ..'%s' ) then
			result[ #result + 1 ] = parts[ index ]

		elseif not done then
			result[ #result + 1 ] = segment
			done = true
		end
	end

	if not done then
		result[ #result + 1 ] = segment
	end

	return save( self, result )
end



--- Replace the geometry segment and update the shape type.
--
-- @param (table) self - Shape instance.
-- @param (string) definition - New geometry (e.g. `"ellipse 10,10,5,5"`).
-- @return (table) Shape instance.
local function setDefinition( self, definition )
	local parts = split( self.content )

	parts[1]  = definition
	self.type = definition:match( '^%a+' ):lower()

	return save( self, parts )
end



--- Get the geometry segment, lowercased.
--
-- @param (table) self - Shape instance.
-- @return (string)
local function definitionOf( self )
	return ( split( self.content )[1] or '' ):lower()
end



--- Check whether a geometry method makes sense for the current shape type.
-- A zero sized rectangle is an empty slot and accepts any geometry.
--
-- @param (table) self - Shape instance.
-- @param (string) method - Method name, used in the warning.
-- @param (string) kind - Geometry of the method: `rectangle`, `ellipse` or `path`.
-- @return (boolean) `false` after logging a warning.
local function accepts( self, method, kind )
	local current = PATH_TYPES[ self.type ] and 'path' or self.type
	local isEmpty = definitionOf( self ):match( '^rectangle%s+0%s*,%s*0%s*,%s*0%s*,%s*0[%s,0]*$' )

	if current == kind or isEmpty then
		return true
	end

	utils.warn( ('shape:%s() ignored: "%s" %s is a %s shape'):format( method, self.meter.name, self.name, self.type ))
	return false
end



--- Tell a radial gradient definition from a linear one.
-- The linear head is an angle, the radial head has comma separated values.
--
-- @param (string) definition - Gradient definition containing `|`.
-- @return (boolean)
local function isRadial( definition )
	return definition:match( '^[^|]*' ):find( ',' ) ~= nil
end



--- Parse a gradient stop written as `"color ; position"` or `"position color"`.
-- The position may be a fraction (`0.5`) or a percentage (`50%`).
--
-- @param (string) stop - Gradient stop.
-- @return (string|nil) Stop as `"color;position"`, or `nil` when invalid.
local function parseStop( stop )
	local color, position = stop:match( '^%s*(.-)%s*;%s*(.-)%s*$' )

	if not color then
		position, color = stop:match( '^%s*(%-?%d*%.?%d+%%?)%s+(.-)%s*$' )
	end

	if not color or color == '' then
		return nil
	end

	local percent = position:match( '^(%-?%d*%.?%d+)%%$' )

	if percent then
		position = percent / 100

	elseif not tonumber( position ) then
		return nil
	end

	return utils.color( color ) ..';'.. position
end



--- Write a gradient option and point a modifier to it.
--
-- @param (table) self - Shape instance.
-- @param ("fill"|"stroke") target - Modifier using the gradient.
-- @param ("linearGradient"|"radialGradient") kind - Gradient type.
-- @param (string) definition - Gradient option value.
-- @return (table) Shape instance.
local function applyGradient( self, target, kind, definition )
	local current = getModifier( self, target )
	local currentKind, name

	if current then
		currentKind, name = current:match( '^(%a+gradient)1?%s+(%S+)' )
	end

	if not name then
		GRADIENT = GRADIENT + 1
		name = 'gradient'.. GRADIENT
	end

	self.meter:option( name, definition )

	if currentKind ~= kind:lower() then
		self.meter:option( self.name, '' )
		setModifier( self, target, target ..' '.. kind ..' '.. name )
	end

	return self
end



-- local clone = function( self, super )
-- 	self.id = super.id

-- 	self.option = function( self, option, value, config )
-- 		local ok, result = pcall( super.option, super, option, value, config )
-- 		return result
-- 	end

-- 	self.event = function( self, events, callback )
-- 		local ok, result = pcall( super.event, super, events, callback )
-- 		return result
-- 	end

-- 	self.update = function( self )
-- 		super:update()
-- 		return self
-- 	end

-- 	return self
-- end





--- Construct a new Shape instance bound to a meter.
-- Builds a shape wrapper (inheriting some `meter` methods via `utils.clone`)
-- for a specific `Shape`/`Shape2`/`Shape3`... option. If the option does
-- not yet exist in the meter, it is initialized with a default rectangle
-- and a placeholder value, avoiding a Rainmeter error state. If it
-- already exists, its current type is detected from the stored content.
--
-- @param (table) super - The base meter instance (from `meter()` factory).
-- @param (string) name - The meter's name (unused directly, kept for reference).
-- @param (number|string) [index] - Numeric suffix for indexed shapes (`""`, `2`, `3`, ...).
-- @return (table) New Shape instance bound to the given option slot.
--
-- @usage local shape = construct( meterInstance, "Graph" )      -- Shape
-- @usage local shape2 = construct( meterInstance, "Graph", 2 )  -- Shape2
local function construct( super, name, index )
	local class = utils.clone( {}, super )
	class.name = 'shape'.. ( index and index or '' )
	class.meter = super

	class.content = class.meter:option( class.name )
	if not class.content then
		class.content = 'rectangle 0,0,0,0|strokeWidth 0'
		class.meter:option( class.name, 'rectangle 0,0,0,0' )
		class.type = 'rectangle'

	else
		class.type = class.content:gsub( '(%w+).*', '%1' ):lower()

	end

	return setmetatable( class, M )
end




--- Create or modify a rectangle shape.
-- Defines the rectangle geometry for the current shape entry.
-- If called without arguments, returns the current rectangle parameters.
--
-- @param (number|string) left   - Left coordinate
-- @param (number|string) top    - Top coordinate
-- @param (number|string) width  - Rectangle width
-- @param (number|string) height - Rectangle height
-- @return (table) Shape instance
-- @return (string|nil) When used as getter.
--
-- @usage
-- shape:rectangle(0,0,200,100)
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#Rectangle
function M:rectangle( left, top, width, height, radiusX, radiusY )
	local getter = not left and not top and not width

	if not accepts( self, 'rectangle', 'rectangle' ) then
		if getter then
			return nil
		end

		return self
	end

	if getter then
		return definitionOf( self ):match( '^rectangle%s+(.*)$' )
	end

	height = height and height or width
	radiusX = radiusX and radiusX or 0
	radiusY = radiusY and radiusY or radiusX


	return setDefinition( self,
		'rectangle '.. left ..','.. top ..','.. width ..','.. height ..','.. radiusX ..','.. radiusY
	)
end



--- Create or modify an ellipse shape.
-- Defines an ellipse primitive with center coordinates
-- and horizontal/vertical radii.
--
-- If called without parameters the current ellipse
-- definition is returned.
--
-- @param (number|string) x Center X coordinate.
-- @param (number|string) y Center Y coordinate.
-- @param (number|string) radiusX Horizontal radius.
-- @param (number|string) radiusY Vertical radius.
-- @return (table) Shape instance
-- @return (string|nil) When used as getter.
--
-- @usage shape:ellipse(100,50,40,40)
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#Ellipse
function M:ellipse( left, top, radiusX, radiusY )
	local getter = not left and not top and not radiusX and not radiusY

	if not accepts( self, 'ellipse', 'ellipse' ) then
		if getter then
			return nil
		end

		return self
	end

	if getter then
		return definitionOf( self ):match( '^ellipse%s+(.*)$' )
	end

	radiusY = radiusY and radiusY or radiusX

	return setDefinition( self, 'ellipse '.. left ..','.. top ..','.. radiusX ..','.. radiusY )
end



-- Letters accepted in place of the Rainmeter segment names.
local LETTERS = {
	m = 'lineTo', l = 'lineTo', h = 'lineTo', v = 'lineTo', c = 'curveTo',
	s = 'curveTo', q = 'curveTo', a = 'arcTo', z = 'closePath'
}

-- Rainmeter segments, kept as they are written.
local SEGMENTS = {
	lineto = true, curveto = true, arcto = true, closepath = true,
	setnostroke = true, setroundjoin = true
}

-- Values that are not plain numbers: formulas, section and regular variables.
local UNITS = { ['('] = '^%b()', ['['] = '^%b[]', ['#'] = '^#[^#]*#' }



-- Read the values from `index` up to the next letter or segment name.
-- Returns them and the index where they end.
local function readValues( text, index )
	local values = {}

	while true do
		index = text:find( '[^%s,|]', index ) or ( #text + 1 )

		local start = index

		while index <= #text do
			local char = text:sub( index, index )
			local unit = UNITS[ char ]
			-- the `e` of a number such as `1e-5` is not a letter
			local exponent = index > start and text:match( '^[eE][%+%-]?%d+', index )

			if unit then
				local found = text:match( unit, index )
				index = index + ( found and #found or 1 )

			elseif exponent then
				index = index + #exponent

			elseif char:match( '[%s,|%a]' ) then
				break

			else
				index = index + 1
			end
		end

		if index == start then
			return values, index
		end

		values[ #values + 1 ] = text:sub( start, index - 1 )
	end
end



-- Write a path with the Rainmeter segment names. Letters only stand for the
-- names, the values keep their order. Returns `nil` and a message on error.
local function toPath( text )
	local index = text:find( '[^%s,|]' ) or ( #text + 1 )

	-- the starting point comes first, with or without `M`
	if text:match( '^[Mm]', index ) then
		index = index + 1
	end

	local values
	values, index = readValues( text, index )

	if #values < 2 then
		return nil, 'no starting point'
	end


	local x, y = values[1], values[2] -- current point, used by `H`, `V` and `S`
	local out  = { table.concat( values, ',' )}
	local startX, startY = x, y -- where the current figure began
	local moved    = false      -- `M` was used again after the start
	local noStroke = false

	while index <= #text do
		local word = text:match( '^%a+', index )

		if not word then
			return nil, 'unexpected "'.. text:sub( index, index + 10 ) ..'"'
		end

		local name, letter

		if SEGMENTS[ word:lower() ] then
			name = word

		else
			word   = word:sub( 1, 1 )
			letter = word:lower()
			name   = LETTERS[ letter ]

			if not name then
				return nil, 'unknown command "'.. word ..'"'
			end
		end

		values, index = readValues( text, index + #word )

		if letter == 'z' then
			-- `ClosePath` only fits the end of a path with a single figure
			if index > #text and not moved then
				values = { '1' }

			else
				name, values = 'lineTo', { startX, startY }
			end

		elseif letter == 'm' then
			if #values < 2 then
				return nil, 'missing values for "'.. word ..'"'
			end

			-- Rainmeter has no move: the way to the new point has no stroke
			moved = true
			startX, startY = values[1], values[2]
			x, y = startX, startY

			if not noStroke then
				out[ #out + 1 ] = 'SetNoStroke 1'
				out[ #out + 1 ] = 'lineTo '.. table.concat( values, ',' )
				name, values = 'SetNoStroke', { '0' }
			end

		elseif #values == 0 then
			return nil, 'missing values for "'.. word ..'"'

		elseif letter == 'h' then
			values = { values[1], y }

		elseif letter == 'v' then
			values = { x, values[1] }

		elseif letter == 's' then
			-- the first control point is the current point
			table.insert( values, 3, x )
			table.insert( values, 4, y )
		end

		local kind = name:lower()

		if kind == 'lineto' or kind == 'curveto' or kind == 'arcto' then
			x, y = values[1], values[2] or y

		elseif kind == 'setnostroke' then
			noStroke = values[1] == '1'
		end

		out[ #out + 1 ] = name ..' '.. table.concat( values, ',' )
	end


	return table.concat( out, '|' )
end



--- Define a path-based shape.
-- Accepts a simplified path syntax similar to SVG commands.
-- The method automatically converts commands to Rainmeter
-- path segments such as LineTo, CurveTo, and ArcTo.
--
-- Supported commands include:
--   `M` → Move to
--   `L` → Line to
--   `V` → Vertical Line to.   Set Y and use last X
--   `H` → Horizontal Line to. Set X and use last Y
--   `C` → Cubic bezier
--   `S` → Cubic bezier using last X Y.
--   `Q` → Quadratic bezier curve
--   `A` → Elliptical arc
--   `Z` → Close path
--
-- The letters only shorten the segment names: the values keep the Rainmeter
-- order, so `A` is written as `ArcTo`, and `C` or `Q` as `CurveTo`. Rainmeter
-- syntax is accepted too. A path that cannot be read is ignored, with a warning.
--
-- `M` after the start draws no stroke, and `Z` then closes the current part
-- only. Rainmeter still has a single figure, so a fill crosses the moves.
--
-- @param (string) path - Path definition string.
-- @return (table) Shape instance
-- @return (string|nil) When used as getter.
--
-- @usage shape:path("0,0 L 100,0 L 100,50 Z")
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#Path
-- @see https://developer.mozilla.org/en-US/docs/Web/SVG/Tutorials/SVG_from_scratch/Paths
--
-- Path Editor
-- @see https://github.com/Yqnn/svg-path-editor
function M:path( inner )
	if not accepts( self, 'path', 'path' ) then
		if inner then
			return self
		end

		return nil
	end

	local Name = definitionOf( self ):match( '^path1?%s+(%S+)' )

	-- Getter
	if not inner then
		if Name then
			return self.meter:option( Name )
		end

		return nil
	end


	local converted, message = toPath( tostring( inner ))

	if not converted then
		utils.warn( 'shape:path() ignored: '.. message ..' in "'.. self.meter.name ..'"' )
		return self
	end

	inner = converted

	if Name then
		self.meter:option( Name, inner )

	else
		DRAWS = DRAWS + 1
		self.meter:option( 'paths' .. DRAWS, inner )
		setDefinition( self, 'path paths' .. DRAWS )
	end

	self.type = 'path'
	self.contentPath = inner
	return self
end



--- Define a polyline shape.
-- Creates a sequence of connected line segments.
--
-- @param (string) points - List of points `"x1,y1 x2,y2 x3,y3"`.
-- @return (table) Shape instance
--
-- @usage shape:polyline("0,0 50,20 100,0")
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#Path
function M:polygon( points )
	return self:polyline( points, true )
end



--- Define a polyline shape.
-- Creates a path using a flat numeric coordinate array.
-- Similar to `polygon`, but does not automatically close the path.
--
-- @param (table) points - Flat coordinate array.
-- @param (boolean) [close=false] - Close the path automatically.
-- @return (table) Shape instance
--
-- @usage
-- shape:polyline({0,0, 50,50, 100,0})
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#Path
function M:polyline( points, close )
	if not accepts( self, close and 'polygon' or 'polyline', 'path' ) then
		return self
	end

	if type( points ) ~= 'table' or #points < 2 then
		utils.warn( 'shape:polyline() ignored: expected a table of coordinates for "'.. self.meter.name ..'"' )
		return self
	end

	local name = definitionOf( self ):match( '^path1?%s+(%S+)' )
	local out = {}

	out[1] = points[1] ..','.. points[2]

	local index = 2
	for indice = 3, #points, 2 do
		out[ index ] = 'lineTo '.. points[ indice ] ..','.. points[ indice + 1 ]
		index = index + 1
	end

	if close then
		out[ index ] = 'closePath 1'
		self.type = 'polygon'
	else
		self.type = "polyline"
	end


	local inner = table.concat( out, '|' )
	self.contentPath = inner

	if name then
		self.meter:option( name, inner )

	else
		DRAWS = DRAWS + 1
		local pathName = 'paths'.. DRAWS
		local shapeType = self.type

		self.meter:option( pathName, inner )
		setDefinition( self, 'path ' .. pathName )
		self.type = shapeType
	end

	return self
end



--- Create or modify an line shape.
-- Basic shape used to create a line connecting two points.
--
-- @param (number) startx - Coordinate of the starting point of the line.
-- @param (number) starty - Coordinate of the starting point of the line.
-- @param (number) endx - Coordinate of the ending point of the line.
-- @param (number) Y - Coordinate of the ending point of the line.
-- @return (table) Shape instance
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#Line
function M:line( startx, starty, endx, endy )
	local value = definitionOf( self ):match( '^line%s+(.*)$' )

	print( value )
	return self
end



-- @see https://docs.rainmeter.net/manual/meters/shape/#Arc
-- shape:arc



-- @see https://docs.rainmeter.net/manual/meters/shape/#Curve
-- shape:curve



--- Set or get the fill color.
--
-- Supports multiple formats:
--   RGB         → fill(255,0,0)
--   RGBA        → fill(255,0,0,150)
--   Hex         → fill("FF0000")
--   Short hex   → fill("f00")
--   Transparent → fill("transparent")
--
-- @param (number|string) r - Red value or Hex string.
-- @param (number) [g] - Green value.
-- @param (number) [b] - Blue value.
-- @param (number) [a] - Alpha value (0-255).
-- @return (table) Shape instance
-- @return (string|nil) When used as getter.
--
-- @usage
-- shape:fill(255,0,0)
-- shape:fill(255,0,0,120)
-- shape:fill("FF0000")
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#Fill
function M:fill( red, green, blue, alpha )
	-- Detects whether gradients will be used and redirects to another function.
	if type( red ) == 'string' and red:find( '|', 1, true ) then
		if isRadial( red ) then
			return self:rgradient( red )
		end

		return self:lgradient( red )
	end


	-- Getter
	if not red and not green and not blue and not alpha then
		local value = getModifier( self, 'fill' )

		if not value then
			return 'FFFFFF'
		end

		-- if linear or radial gradient
		local name = value:match( '^%a+gradient1?%s+(%S+)' )

		if name then
			local stops = tostring( self.meter:option( name ) or '' ):gsub( '^[%s%-+]*%d+%.*%d*%s*|%s*', '' )
			return stops, name
		end

		return value:match( '^color%s+(.*)$' ) or value
	end


	local color = utils.color( red, green, blue, alpha )

	if not color then
		utils.warn( 'shape:fill() ignored: invalid color for "'.. self.meter.name ..'"' )
		return self
	end

	return setModifier( self, 'fill', 'fill color '.. color )
end



--- Set or get the stroke color.
-- Defines the outline color of the shape.
--
-- @param (number) r - Red component.
-- @param (number) g - Green component.
-- @param (number) b - Blue component.
-- @param (number) a - Alpha component.
-- @return (table) Shape instance
--
-- @usage shape:strokecolor(255,255,255)
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#Stroke
function M:strokecolor( red, green, blue, alpha )
	-- Detects whether gradients will be used and redirects to another function.
	if type( red ) == 'string' and red:find( '|', 1, true ) then
		if isRadial( red ) then
			return self:rgradient( red, 'stroke' )
		end

		return self:lgradient( red, 'stroke' )
	end


	-- Getter
	if not red and not green and not blue and not alpha then
		local value = getModifier( self, 'stroke' )

		if not value then
			return '000000'
		end

		-- If linear or radial gradient
		local name = value:match( '^%a+gradient1?%s+(%S+)' )

		if name then
			local attr  = tostring( self.meter:option( name ) or '' )
			local angle = attr:match( '^([%s%-+]*%d+%.*%d*%s*)|' )
			local color = attr:gsub( '^[%s%-+]*%d+%.*%d*%s*|%s*', '' )
			return attr, angle, color, name
		end

		return value:match( '^color%s+(.*)$' ) or value
	end


	local color = utils.color( red, green, blue, alpha )

	if not color then
		utils.warn( 'shape:strokecolor() ignored: invalid color for "'.. self.meter.name ..'"' )
		return self
	end

	return setModifier( self, 'stroke', 'stroke color '.. color )
end



--- Set or get the stroke width.
-- Defines the thickness of the shape outline.
--
-- @param (number) [width] - Stroke width in pixels.
-- @return (table) Shape instance
--
-- @usage shape:strokewidth(2)
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#StrokeWidth
function M:strokewidth( width )
	if width == nil then
		return getModifier( self, 'strokewidth' )
	end

	return setModifier( self, 'strokewidth', 'strokeWidth '.. width )
end



--- Set the stroke line join style.
-- Determines how two connected stroke segments join.
--
-- @param ("miter"|"bevel"|"round") type - Join style.
-- @param (float) limit - Specify how sharp the miter joints can be (the default is 10.0).
-- @return (table) Shape instance
--
-- @usage
-- shape:strokelinejoin("round")
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#StrokeLineJoin
function M:strokelinejoin( type, limit )
	-- Getter
	if not type and not limit then
		local value = getModifier( self, 'strokelinejoin' )

		if not value then
			return nil
		end

		return value:match( '^%a+' ), value:match( ',%s*([%d%.]+)' )
	end


	if not type then
		utils.warn( 'shape:strokelinejoin() ignored: missing join style for "'.. self.meter.name ..'"' )
		return self
	end

	limit = limit and ( ','.. limit ) or ''

	return setModifier( self, 'strokelinejoin', 'strokelinejoin '.. type .. limit )
end



--- Set the starting cap style for strokes.
-- Defines the cap applied to the beginning of stroke segments.
--
-- @param ("round"|"square"|"butt") [captype] - Cap style. Omit to use as getter.
-- @return (table) Shape instance
-- @return (string|nil) When used as getter.
--
-- @usage shape:strokestartcap("round")
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#StrokeStartCap
function M:strokestartcap( captype )
	if captype == nil then
		return getModifier( self, 'strokestartcap' )
	end

	return setModifier( self, 'strokestartcap', 'strokestartcap '.. captype )
end



--- Set or get the stroke dash offset.
-- Defines the starting offset into the dash pattern, useful for
-- animating dashed strokes.
--
-- @param (number) [offset] - Offset in pixels. Omit to use as getter.
-- @return (table) Shape instance
-- @return (string|nil) When used as getter.
--
-- @usage shape:strokedashoffset(10)
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#StrokeDashOffset
function M:strokedashoffset( offset )
	if offset == nil then
		return getModifier( self, 'strokedashoffset' )
	end

	return setModifier( self, 'strokedashoffset', 'strokedashoffset '.. offset )
end



--- Set or get the stroke dash cap style.
-- Defines the cap style applied to the ends of each dash segment.
--
-- @param ("round"|"square"|"butt") [dashType] - Dash cap style. Omit to use as getter.
-- @return (table) Shape instance
-- @return (string|nil) When used as getter.
--
-- @usage shape:strokedashcap("round")
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#StrokeDashCap
function M:strokedashcap( dashType )
	if dashType == nil then
		return getModifier( self, 'strokedashcap' )
	end

	return setModifier( self, 'strokedashcap', 'strokedashcap '.. dashType )
end



--- Set or get the stroke dash pattern.
-- Defines the length of dashes and gaps to create a dashed stroke line.
--
-- @param (number) [dashSize] - Length of each dash, in pixels.
-- @param (number) [gapSize] - Length of each gap, in pixels.
-- @return (table) Shape instance
-- @return (number|nil) dashSize, (number|nil) gapSize - When used as getter.
--
-- @usage shape:strokedashes(4, 2)
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#StrokeDashes
function M:strokedashes( dashSize, gapSize )
	if not dashSize and not gapSize then
		local value = getModifier( self, 'strokedashes' ) or ''
		local val1, val2 = value:match( '^([%d%.]+)%s*,%s*([%d%.]+)' )
		return tonumber( val1 ), tonumber( val2 )
	end


	dashSize = dashSize or gapSize
	gapSize  = gapSize or dashSize

	return setModifier( self, 'strokedashes', 'strokedashes '.. dashSize ..','.. gapSize )
end



--- Apply a scale transformation.
-- Scales the shape relative to an anchor point.
--
-- @param (number) axisX - Horizontal scale factor.
-- @param (number) axisY - Vertical scale factor.
-- @param (number) anchorX - Anchor X coordinate.
-- @param (number) anchorY - Anchor Y coordinate.
-- @return (table) Shape instance
--
-- @usage
-- shape:scale(1.5)
-- shape:scale(1.5,1.5,50)
-- shape:scale(1.5,1.5,50,50)
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#Scale
function M:scale( axisX, axisY, anchorX, anchorY )
	if not axisX and not axisY and not anchorX and not anchorY then
		return getModifier( self, 'scale' ) or '1,1'
	end

	axisY = axisY and axisY or axisX
	anchorY = anchorY and anchorY or anchorX

	local anchor = anchorX and ( ','.. anchorX ..','.. anchorY ) or ''

	return setModifier( self, 'scale', 'scale '.. axisX ..','.. axisY .. anchor )
end



--- Create a linear gradient fill.
-- Defines a Rainmeter gradient option and applies it
-- to the current shape fill.
--
-- @param (string) value - Gradient color stops
-- @param ("fill"|"stroke") [modifier="fill"] - You reference this in the shape Fill or Stroke modifiers.
-- @return (table) Shape instance
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#DefiningGradients
function M:gradient( value, modifier )
	modifier = modifier:lower() or 'fill'

	-- local find = self.content:lower():match( modifier.. '%s+[lringadet]+%s+([%s,%d%w]+)' )
	local tipo = 'LinearGradient'
	if value:match( '^[%d%s-]+,[%d%s-]+|' ) then
		tipo = 'radial'
	end


	if attr then
		-- Remove fill attribute
		self.content = self.content:lower():gsub( '|%s*'.. modifier ..'%s+[lringadet]+%s+[%s,%d%w]+%s*', '' )

		GRADIENT = GRADIENT + 1
		value = 'gradient'.. GRADIENT

		self.content = self.content ..'|'.. modifier .. ' ' ..tipo.. ' gradient' ..GRADIENT
		self.meter:option( self.name, self.content )
	end
end



--- Create a linear gradient fill.
-- Defines a Rainmeter gradient option and applies it
-- to the current shape fill or stroke.
--
-- @param (number|string) angle - Gradient angle, or the whole definition.
-- @param (string) ... - Color stops, as `"position color"` or `"color ; position"`.
--   The last argument may be `"fill"` (default) or `"stroke"`.
-- @return (table) Shape instance
--
-- @usage
-- shape:lgradient(90, "0 255, 10, 10", ".9 20, 20, 255, 250")
-- shape:lgradient(90, "0% 10, 10, 10", "90% 20, 20, 20, 254")
-- shape:lgradient(90, "f00 ; 0", "transparent ; 1", "stroke")
-- shape:lgradient("90 | 10, 10, 10 ; 0.0 | 20, 20, 20, 254 ; 1.0")
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#LinearGradient
function M:lgradient( angle, ... )
	local result = ''
	local arg    = { ... }
	local tipo   = 'fill'

	if arg[ #arg ] == 'fill' or arg[ #arg ] == 'stroke' then
		tipo = table.remove( arg )
	end


	-- organize syntax
	for index = 1, #arg do
		local stop = parseStop( arg[ index ])

		if not stop then
			utils.warn( 'shape:lgradient() ignored: invalid color stop "'.. arg[ index ] ..'"' )
			return self
		end

		result = result ..'|'.. stop
	end


	result = ( angle .. result ):gsub( '%s*', '' )

	return applyGradient( self, tipo, 'linearGradient', result )
end



--- Create a radial gradient fill.
-- Similar to `lgradient` but produces a radial gradient.
--
-- Numbers follow Rainmeter's order: `centerX, centerY, offsetX, offsetY,
-- radiusX, radiusY`. With exactly three numbers, the third one is the radius.
--
-- @param (number|string) ... - Numbers and color stops (`"position color"` or
--   `"color ; position"`), or the whole definition as a single string. The last
--   argument may be `"fill"` (default) or `"stroke"`.
-- @return (table) Shape instance
--
-- @usage
-- shape:rgradient(50, 50, 40, "255,0,0 ; 0", "0,0,255 ; 1")
-- shape:rgradient("50,50 | 255,0,0 ; 0 | 0,0,255 ; 1", "stroke")
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#RadialGradient
function M:rgradient( ... )
	local arg  = { ... }
	local tipo = 'fill'
	local result

	if arg[ #arg ] == 'fill' or arg[ #arg ] == 'stroke' then
		tipo = table.remove( arg )
	end


	if #arg == 1 and type( arg[1] ) == 'string' and arg[1]:find( '|', 1, true ) then
		result = arg[1]

	else
		local numbers = {}
		local stops   = ''

		for index = 1, #arg do -- organize syntax.
			if type( arg[ index ]) == 'number' then
				numbers[ #numbers + 1 ] = arg[ index ]

			else
				local stop = parseStop( arg[ index ])

				if not stop then
					utils.warn( 'shape:rgradient() ignored: invalid color stop "'.. tostring( arg[ index ]) ..'"' )
					return self
				end

				stops = stops ..'|'.. stop
			end
		end


		if #numbers == 3 then
			local radius = numbers[3]
			numbers = { numbers[1], numbers[2], 0, 0, radius, radius }
		end

		while #numbers < 2 do
			numbers[ #numbers + 1 ] = 0
		end

		result = table.concat( numbers, ',' ) .. stops
	end


	result = result:gsub( '%s*', '' )

	return applyGradient( self, tipo, 'radialGradient', result )
end



--- !!!TESTING!!!
--- Get or translate the minimum Y coordinate of a shape.
-- Intended to read (getter) or shift (setter) all Y coordinates found
-- in the shape's path/polygon data or inline parameters.
-- NOTE: experimental/incomplete — the setter branch computes new Y
-- values locally but does not persist them back to `self.content`
-- or the meter option.
--
-- @param (number) [move] - Amount to add to each Y coordinate. Omit to use as getter.
-- @return (number) Minimum Y coordinate found, when used as getter.
-- @return (table) Shape instance, when used as setter (see note above).
--
-- @usage local minY = shape:trasnlatey()
function M:trasnlatey( move )
	local result
	local content

	if self.type == 'path' or self.type == 'polygon' then
		local option = self.content:match( '^%s*path%s+([%d%w]+)' )
		content = self.meter:option( option ):lower()
			:gsub( 'closepath%s+[10]', '' )
			:gsub( '|', '' )
			:gsub( '[a-zA-Z]+', '' )

	else
		content = self.content:match( '^%s*[a-zA-Z]+%s+([^|]+)' )
	end


	if not move then -- Getter
		for value in content:gmatch( '[%d%.]+%s*,%s*[%d%.]+' ) do
			value = tonumber( value:match( ',(%s*[%d.]+)' ))
			result = math.min( result or value, value )
		end
		return result


	else -- Setter
		for value in content:gmatch( '[%d%.]+%s*,%s*[%d%.]+' ) do
			value = tonumber( value:match( ',(%s*[%d.]+)' ))
			value = value + move
		end
	end

	return self
end



--- Create a new shape entry in the meter.
-- Automatically finds the first available shape slot, including the base
-- `Shape` (no index) and subsequent indexed shapes (`Shape2`, `Shape3`, etc.).
--
-- If no shapes exist yet, this will create and return the base `Shape`.
-- Otherwise, it will create the next available indexed shape.
--
-- @return (table) New Shape instance
--
-- @usage
-- local shape1 = meter("Graph"):rectangle(0,0,100,50) -- creates Shape
-- local shape2 = shape1:add() -- creates Shape2
-- shape2:ellipse(50,25,20,20)
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#Shape
function M:add()
	local index = self:length() +1
	local key =
		index == 1
		and 'shape'
		or ( 'shape'.. index )

	return construct( self.meter, self.meter.name, index ~= 1 and index or '' )
end



--- Retrieve an existing shape by index.
-- Returns a shape instance corresponding to the given index if it exists.
-- The base `Shape` is represented by index `1` or `nil`.
--
-- This method does not create new shapes. If the requested shape does not
-- exist, it returns `nil`.
--
-- @param (number) index - Shape index (`1` for base `Shape`, `2+` for `Shape2`, etc.).
-- @return (table|nil) Existing shape instance, or `nil` if not found.
--
-- @usage
-- local base = shape:shape()   -- retrieves Shape
-- local s2   = shape:shape(2)  -- retrieves Shape2 (if it exists)
--
-- if not s2 then
--   s2 = shape:add()  -- explicitly create Shape2
-- end
--
-- @see https://docs.rainmeter.net/manual/meters/shape/#Shape
function M:shape( index )
	index = index or 1

	local key =
		index == 1
		and 'shape'
		or ( 'shape'.. index )

	if self.meter:option( key ) then
		return construct( self.meter, self.meter.name, index ~= 1 and index or '' )
	end

	return nil
end



--- Count how many shape entries currently exist in the meter.
-- Walks the `Shape`, `Shape2`, `Shape3`... options sequentially and
-- stops at the first one that is missing.
--
-- @return (number) Number of active shape entries found.
--
-- @usage local total = shape:length()
function M:length()
	local index = 1

	while true do
		local key = (
			index == 1
			and 'shape'
			or 'shape'.. index
		)

		local exist = self.meter:option( key )
		if exist and exist ~= 'none' then
			index = index + 1
		else
			break
		end
	end

	return index -1
end



return construct
