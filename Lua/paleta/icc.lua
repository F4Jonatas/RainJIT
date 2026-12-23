--- paleta/icc.lua
-- Converts pixels to sRGB from the ICC profile of an image.
--
-- Only RGB profiles described by a matrix and three curves are handled, which
-- covers sRGB, Adobe RGB, Display P3 and ProPhoto. The math is done in floating
-- point and rounded once at the end, as browsers do.
--
-- @submodule paleta
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License

local ffi = require( 'ffi' )

local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local COARSE = 4095

-- sRGB to XYZ (D50), and its inverse.
local SRGB_TO_XYZ = { 0.436065674, 0.385147095, 0.143066406, 0.222488403, 0.716873169, 0.060607910, 0.013916016, 0.097076416, 0.714096069 }

local function inverse( m )
	local a, b, c, d, e, f, g, h, i = unpack( m )
	local det = a * ( e * i - f * h ) - b * ( d * i - f * g ) + c * ( d * h - e * g )
	return { ( e * i - f * h ) / det, ( c * h - b * i ) / det, ( b * f - c * e ) / det,
		( f * g - d * i ) / det, ( a * i - c * g ) / det, ( c * d - a * f ) / det,
		( d * h - e * g ) / det, ( b * g - a * h ) / det, ( a * e - b * d ) / det }
end

local XYZ_TO_SRGB = inverse( SRGB_TO_XYZ )



local function decode( x )
	return x <= 0.04045 and x / 12.92 or (( x + 0.055 ) / 1.055 ) ^ 2.4
end



-- `threshold[n]` is the linear value from which the sRGB level is at least n.
local threshold = ffi.new( 'double[257]' )
for n = 1, 255 do
	threshold[n] = decode(( n - 0.5 ) / 255 )
end
threshold[256] = math.huge

local start = ffi.new( 'uint8_t[?]', COARSE + 1 )
do
	local n = 0
	for i = 0, COARSE do
		while i / COARSE >= threshold[ n + 1 ] do
			n = n + 1
		end
		start[i] = n
	end
end



--- Rounded 8 bit sRGB level of a linear value, without computing a power.
-- @local
local function encode( v )
	if v <= 0 then return 0 end
	if v >= 1 then return 255 end

	local n = start[ floor( v * COARSE ) ]
	while v >= threshold[ n + 1 ] do
		n = n + 1
	end
	return n
end



local function u16( data, at )
	local a, b = data:byte( at, at + 1 )
	return a * 256 + b
end



local function u32( data, at )
	local a, b, c, d = data:byte( at, at + 3 )
	return (( a * 256 + b ) * 256 + c ) * 256 + d
end



local function fixed( data, at )
	local value = u32( data, at )
	if value >= 2 ^ 31 then value = value - 2 ^ 32 end
	return value / 65536
end



--- Function of a `curv` or `para` tag.
-- @local
local function curve( data, at )
	local kind = data:sub( at, at + 3 )

	if kind == 'curv' then
		local count = u32( data, at + 8 )
		if count == 0 then
			return function( x ) return x end
		end
		if count == 1 then
			local gamma = u16( data, at + 12 ) / 256
			return function( x ) return x ^ gamma end
		end

		local values = {}
		for i = 0, count - 1 do
			values[i] = u16( data, at + 12 + i * 2 ) / 65535
		end

		return function( x )
			local position = x * ( count - 1 )
			local i = floor( position )
			if i >= count - 1 then return values[ count - 1 ] end
			return values[i] + ( values[ i + 1 ] - values[i] ) * ( position - i )
		end
	end

	if kind == 'para' then
		local form = u16( data, at + 8 )
		local sizes = { [0] = 1, 3, 4, 5, 7 }
		local p = {}
		for i = 1, sizes[ form ] do
			p[i] = fixed( data, at + 12 + ( i - 1 ) * 4 )
		end

		local g, a, b, c, d, e, f = unpack( p )
		return function( x )
			if form == 0 then return x ^ g end
			if form == 1 then return x >= -b / a and ( a * x + b ) ^ g or 0 end
			if form == 2 then return x >= -b / a and ( a * x + b ) ^ g + c or c end
			if form == 3 then return x >= d and ( a * x + b ) ^ g or c * x end
			return x >= d and ( a * x + b ) ^ g + e or c * x + f
		end
	end

	error( 'unsupported curve' )
end



--- Tells whether a transform leaves every pixel unchanged.
-- @local
local function isIdentity( matrix, lut )
	for i = 1, 9 do
		local expected = ( i == 1 or i == 5 or i == 9 ) and 1 or 0
		if abs( matrix[i] - expected ) > 0.002 then return false end
	end

	for channel = 1, 3 do
		for v = 0, 255 do
			if encode( lut[ channel ][v] ) ~= v then return false end
		end
	end

	return true
end



local function read( data )
	-- Color space of the pixels and of the connection space.
	if data:sub( 17, 20 ) ~= 'RGB ' or data:sub( 21, 24 ) ~= 'XYZ ' then return end

	local tags = {}
	for i = 0, u32( data, 129 ) - 1 do
		local entry = 133 + i * 12
		tags[ data:sub( entry, entry + 3 ) ] = u32( data, entry + 4 ) + 1
	end

	-- Lookup table profiles take another path.
	if tags.A2B0 then return end

	local columns, lut = {}, {}
	for channel, prefix in ipairs({ 'r', 'g', 'b' }) do
		local xyz = tags[ prefix .. 'XYZ' ]
		for row = 0, 2 do
			columns[ row * 3 + channel ] = fixed( data, xyz + 8 + row * 4 )
		end

		local transfer = curve( data, tags[ prefix .. 'TRC' ] )
		lut[ channel ] = ffi.new( 'double[256]' )
		for v = 0, 255 do
			lut[ channel ][v] = max( 0, min( 1, transfer( v / 255 )))
		end
	end

	local matrix = {}
	for row = 0, 2 do
		for column = 1, 3 do
			matrix[ row * 3 + column ] = XYZ_TO_SRGB[ row * 3 + 1 ] * columns[ column ]
				+ XYZ_TO_SRGB[ row * 3 + 2 ] * columns[ column + 3 ]
				+ XYZ_TO_SRGB[ row * 3 + 3 ] * columns[ column + 6 ]
		end
	end

	return { matrix = matrix, lut = lut, identity = isIdentity( matrix, lut ) }
end



local M = {}



--- Reads an ICC profile.
-- @string data Bytes of the profile.
-- @treturn[1] table Transform to sRGB. Its `identity` field is true when there
-- is nothing to convert.
-- @treturn[2] nil The profile is not a matrix RGB profile.
-- @usage local transform = icc.parse( bytes )
function M.parse( data )
	local ok, transform = pcall( read, data )
	if ok then return transform end
end



--- Converts a BGRA buffer to sRGB in place. Alpha is not changed.
-- @tab transform Value returned by `parse`.
-- @tparam cdata buffer BGRA pixels.
-- @number count Number of pixels.
-- @usage icc.apply( transform, buffer, width * height )
function M.apply( transform, buffer, count )
	local m1, m2, m3, m4, m5, m6, m7, m8, m9 = unpack( transform.matrix )
	local red, green, blue = unpack( transform.lut )

	for at = 0, ( count - 1 ) * 4, 4 do
		local r, g, b = red[ buffer[ at + 2 ]], green[ buffer[ at + 1 ]], blue[ buffer[ at ]]

		buffer[ at + 2 ] = encode( m1 * r + m2 * g + m3 * b )
		buffer[ at + 1 ] = encode( m4 * r + m5 * g + m6 * b )
		buffer[ at ] = encode( m7 * r + m8 * g + m9 * b )
	end
end



return M
