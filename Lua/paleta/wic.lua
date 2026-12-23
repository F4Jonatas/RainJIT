--- paleta/wic.lua
-- Image loading with WIC (Windows Imaging Component).
--
-- Unlike a plain GDI+ load, it converts the pixels from the color profile
-- embedded in the image to sRGB, as browsers do.
--
-- @submodule paleta
-- @author F4Jonatas
-- @copyright F4Jonatas
-- @license GPL v2.0 License

local ffi = require( 'ffi' )
local icc = require( 'paleta.icc' )

ffi.cdef[[
	typedef struct {
		uint32_t data1;
		uint16_t data2;
		uint16_t data3;
		uint8_t data4[8];
	} PaletaGUID;

	int MultiByteToWideChar( unsigned int page, unsigned long flags, const char* str, int len, wchar_t* wide, int size );
	int __stdcall CoInitializeEx( void* reserved, uint32_t mode );
	void __stdcall CoUninitialize( void );
	int __stdcall CoCreateInstance( const PaletaGUID* clsid, void* outer, uint32_t context, const PaletaGUID* iid, void** out );
]]

local ole32 = ffi.load( 'ole32' )

local CP_UTF8 = 65001
local APARTMENT_THREADED = 2
local INPROC_SERVER = 1
local GENERIC_READ = 0x80000000
local CONTEXT_PROFILE = 1
local EXIF_SRGB = 1

local function guid( a, b, c, ... )
	return ffi.new( 'PaletaGUID', a, b, c, { ... })
end

local CLSID_FACTORY = guid( 0xcacaf262, 0x9370, 0x4615, 0xa1, 0x3b, 0x9f, 0x55, 0x39, 0xda, 0x4c, 0x0a )
local IID_FACTORY = guid( 0xec5ec8a9, 0xc395, 0x4314, 0x9c, 0x77, 0x54, 0xd7, 0xa9, 0x35, 0xff, 0x70 )
local FORMAT_32BGRA = guid( 0x6fddc324, 0x4e03, 0x4bfe, 0xb1, 0x85, 0x3d, 0x77, 0x76, 0x8d, 0xc9, 0x0f )

-- Each COM method is `{ vtable slot, signature }`.
local function method( slot, arguments )
	return { slot, ffi.typeof( 'int(__stdcall*)(void*' .. arguments .. ')' ) }
end

local DECODER_FROM_FILE = method( 3, ', const wchar_t*, void*, uint32_t, int, void**' )
local CREATE_CONVERTER = method( 10, ', void**' )
local CREATE_CONTEXT = method( 15, ', void**' )
local CREATE_TRANSFORM = method( 16, ', void**' )
local GET_FRAME = method( 13, ', uint32_t, void**' )
local GET_CONTEXTS = method( 9, ', uint32_t, void**, uint32_t*' )
local GET_SIZE = method( 3, ', uint32_t*, uint32_t*' )
local COPY_PIXELS = method( 7, ', void*, uint32_t, uint32_t, uint8_t*' )
local CONVERT = method( 8, ', void*, const PaletaGUID*, int, void*, double, int' )
local TRANSFORM = method( 8, ', void*, void*, void*, const PaletaGUID*' )
local SET_EXIF_SPACE = method( 5, ', uint32_t' )
local GET_BYTES = method( 7, ', uint32_t, uint8_t*, uint32_t*' )
local GET_EXIF_SPACE = method( 8, ', uint32_t*' )
local GET_TYPE = method( 6, ', int*' )

local RELEASE = ffi.typeof( 'uint32_t(__stdcall*)(void*)' )

local factory
local initialized = false

local M = {}



local function invoke( object, info, ... )
	local vtable = ffi.cast( 'void***', object )[0]
	return ffi.cast( info[2], vtable[ info[1] ])( object, ... )
end



local function call( action, object, info, ... )
	local result = invoke( object, info, ... )
	if result < 0 then
		error( string.format( 'WIC failed to %s (0x%s)', action, bit.tohex( result )), 0 )
	end
end



local function widen( str )
	local size = ffi.C.MultiByteToWideChar( CP_UTF8, 0, str, -1, nil, 0 )
	local wide = ffi.new( 'wchar_t[?]', size )
	ffi.C.MultiByteToWideChar( CP_UTF8, 0, str, -1, wide, size )
	return wide
end



local function release( object )
	local vtable = ffi.cast( 'void***', object )[0]
	ffi.cast( RELEASE, vtable[2] )( object )
end



local function startup()
	if factory then return end

	-- S_FALSE or "changed mode" mean that the host already initialized COM.
	initialized = ole32.CoInitializeEx( nil, APARTMENT_THREADED ) >= 0

	local out = ffi.new( 'void*[1]' )
	local result = ole32.CoCreateInstance( CLSID_FACTORY, nil, INPROC_SERVER, IID_FACTORY, out )
	if result < 0 then
		error( 'WIC is not available (0x' .. bit.tohex( result ) .. ')', 0 )
	end
	factory = out[0]
end



--- Returns a new COM object written to an out parameter.
-- @local
local function create( keep, action, object, info, ... )
	local out = ffi.new( 'void*[1]' )
	-- The arguments may contain nil, so they are counted explicitly.
	local total = select( '#', ... )
	local arguments = { ... }
	arguments[ total + 1 ] = out
	call( action, object, info, unpack( arguments, 1, total + 1 ))
	keep[ #keep + 1 ] = out[0]
	return out[0]
end



--- Color context of the image: its ICC profile, or else its EXIF color space.
-- @local
local function findContext( keep, frame )
	local count = ffi.new( 'uint32_t[1]' )
	if invoke( frame, GET_CONTEXTS, 0, nil, count ) < 0 or count[0] == 0 then return end

	local contexts = ffi.new( 'void*[?]', count[0] )
	for i = 0, count[0] - 1 do
		contexts[i] = create( keep, 'create a color context', factory, CREATE_CONTEXT )
	end
	if invoke( frame, GET_CONTEXTS, count[0], contexts, count ) < 0 then return end

	local kind = ffi.new( 'int[1]' )
	for i = 0, count[0] - 1 do
		if invoke( contexts[i], GET_TYPE, kind ) >= 0 and kind[0] == CONTEXT_PROFILE then
			return contexts[i], CONTEXT_PROFILE
		end
	end

	if invoke( contexts[0], GET_TYPE, kind ) >= 0 then
		return contexts[0], kind[0]
	end
end



--- Bytes of an ICC color context.
-- @local
local function profileBytes( context )
	local size = ffi.new( 'uint32_t[1]' )
	if invoke( context, GET_BYTES, 0, nil, size ) < 0 or size[0] == 0 then return end

	local bytes = ffi.new( 'uint8_t[?]', size[0] )
	if invoke( context, GET_BYTES, size[0], bytes, size ) < 0 then return end

	return ffi.string( bytes, size[0] )
end



--- Returns the frame converted to sRGB by WIC, or nil when it cannot be done.
-- @local
local function transformSRGB( keep, frame, context )
	local srgb = create( keep, 'create a color context', factory, CREATE_CONTEXT )
	call( 'set the sRGB space', srgb, SET_EXIF_SPACE, EXIF_SRGB )

	local transform = create( keep, 'create a color transform', factory, CREATE_TRANSFORM )
	-- Some pixel formats cannot be transformed. Those images are read as they are.
	if invoke( transform, TRANSFORM, frame, context, srgb, FORMAT_32BGRA ) < 0 then return end

	return transform
end



--- Converts a source to BGRA and copies its pixels.
-- @local
local function copy( keep, source )
	local converter = create( keep, 'create a converter', factory, CREATE_CONVERTER )
	call( 'convert the image', converter, CONVERT, source, FORMAT_32BGRA, 0, nil, 0, 0 )

	local size = ffi.new( 'uint32_t[2]' )
	call( 'read the size', converter, GET_SIZE, size, size + 1 )
	local width, height = size[0], size[1]

	local bytes = width * height * 4
	local buffer = ffi.new( 'uint8_t[?]', bytes )
	call( 'read the pixels', converter, COPY_PIXELS, nil, width * 4, bytes, buffer )

	return buffer, width, height
end



--- Position of the two source pixels around a target pixel, and the weight of the second.
-- @local
local function neighbors( target, sourceSize, targetSize )
	local position = math.max( 0, ( target + 0.5 ) * sourceSize / targetSize - 0.5 )
	local first = math.floor( position )
	return first, math.min( sourceSize - 1, first + 1 ), position - first
end



--- Bilinear resize, as a browser canvas does.
--
-- The WIC scaler is not used because its rounding differs enough to change the
-- colors chosen by the quantizer.
-- @local
local function resize( source, sw, sh, width, height )
	local target = ffi.new( 'uint8_t[?]', width * height * 4 )

	for y = 0, height - 1 do
		local y0, y1, wy = neighbors( y, sh, height )

		for x = 0, width - 1 do
			local x0, x1, wx = neighbors( x, sw, width )
			local a, b = ( y0 * sw + x0 ) * 4, ( y0 * sw + x1 ) * 4
			local c, d = ( y1 * sw + x0 ) * 4, ( y1 * sw + x1 ) * 4
			local wa, wb = ( 1 - wx ) * ( 1 - wy ), wx * ( 1 - wy )
			local wc, wd = ( 1 - wx ) * wy, wx * wy
			local out = ( y * width + x ) * 4

			-- Transparent pixels must not contribute their hidden color.
			local opaque = source[ a + 3 ] == 255 and source[ b + 3 ] == 255
				and source[ c + 3 ] == 255 and source[ d + 3 ] == 255
			local alpha = 255

			if not opaque then
				wa, wb = wa * source[ a + 3 ], wb * source[ b + 3 ]
				wc, wd = wc * source[ c + 3 ], wd * source[ d + 3 ]
				alpha = wa + wb + wc + wd

				local scale = alpha > 0 and 1 / alpha or 0
				wa, wb, wc, wd = wa * scale, wb * scale, wc * scale, wd * scale
			end

			for channel = 0, 2 do
				target[ out + channel ] = math.floor( source[ a + channel ] * wa + source[ b + channel ] * wb
					+ source[ c + channel ] * wc + source[ d + channel ] * wd + 0.5 )
			end
			target[ out + 3 ] = math.floor( alpha + 0.5 )
		end
	end

	return target
end



--- Converts the pixels to sRGB when the image declares another color space.
--
-- Matrix profiles are converted here: the WIC transform rounds differently from
-- browsers, and it even changes images that already are sRGB. Other profiles,
-- such as CMYK ones, are left to WIC.
-- @local
local function toSRGB( keep, frame, buffer, count )
	local context, kind = findContext( keep, frame )
	if not context then return buffer end

	if kind == CONTEXT_PROFILE then
		local data = profileBytes( context )
		local transform = data and icc.parse( data )

		if transform then
			if not transform.identity then
				icc.apply( transform, buffer, count )
			end
			return buffer
		end

	else
		local space = ffi.new( 'uint32_t[1]' )
		if invoke( context, GET_EXIF_SPACE, space ) >= 0 and space[0] == EXIF_SRGB then
			return buffer
		end
	end

	local converted = transformSRGB( keep, frame, context )
	if not converted then return buffer end

	local colors = copy( keep, converted )
	-- The color transform does not keep transparency.
	for i = 3, count * 4 - 1, 4 do
		colors[i] = buffer[i]
	end

	return colors
end



local function read( keep, path, width, height )
	local decoder = create( keep, 'load "' .. path .. '"', factory, DECODER_FROM_FILE, widen( path ), nil, GENERIC_READ, 0 )
	local frame = create( keep, 'decode the image', decoder, GET_FRAME, 0 )

	local buffer, w, h = copy( keep, frame )
	buffer = toSRGB( keep, frame, buffer, w * h )

	-- A missing side keeps the aspect ratio.
	if width or height then
		width = width or math.floor( w * height / h + 0.5 )
		height = height or math.floor( h * width / w + 0.5 )

		if width ~= w or height ~= h then
			buffer = resize( buffer, w, h, width, height )
			w, h = width, height
		end
	end

	return { buffer = buffer, width = w, height = h, count = w * h }
end



--- Loads an image as a contiguous BGRA buffer in sRGB.
-- @string path Image file path (UTF-8).
-- @number[opt] width Resize to this width before reading.
-- @number[opt] height Resize to this height before reading.
-- @treturn[1] table `{ buffer, width, height, count }`
-- @treturn[2] nil
-- @treturn[2] string Error message.
-- @usage local image, err = wic.load( 'C:\\photo.jpg', 525 )
function M.load( path, width, height )
	local keep = {}

	local ok, result = pcall( function()
		startup()
		return read( keep, path, width, height )
	end )

	for i = #keep, 1, -1 do
		release( keep[i] )
	end

	if not ok then return nil, result end
	return result
end



-- COM helpers, shared with `paleta.wallpaper`.
M.guid = guid
M.method = method
M.invoke = invoke
M.release = release
M.widen = widen



--- Releases WIC and COM.
-- @usage wic.shutdown()
function M.shutdown()
	if factory then
		release( factory )
		factory = nil

		if initialized then
			ole32.CoUninitialize()
			initialized = false
		end
	end
end



return M
