--- Screen eyedropper with a round magnifier.
-- Picks the color of any pixel on screen. A native window made through FFI
-- takes the place of the cursor and shows the pixels around it, enlarged, with
-- the hex code below. The left button picks, the right button or `Esc` cancel
-- and the arrow keys move one pixel. The window is left out of the screen
-- capture, so it never reads itself.
--
-- The window uses the default Windows procedure, so nothing in it calls back
-- into Lua, and it is destroyed with the Lua state when the skin is refreshed.
--
-- Needs the `timer` and `hotkey` modules of RainJIT.
--
-- @module cor.eyedropper
-- @author F4Jonatas
-- @license GPL v2.0 License
--
-- @usage
-- local eyedropper = require( 'cor.eyedropper' )
--
-- eyedropper.pick( function( r, g, b )
--     if r then
--         print( r, g, b )
--     end
-- end )


local ffi    = require( 'ffi' )
local bit    = require( 'bit' )
local cor    = require( 'cor' )
local timer  = require( 'timer' )
local hotkey = require( 'hotkey' )


-- the functions get their own names, so a script that declares the same ones
-- with other types does not conflict with these
pcall( ffi.cdef, [[
	typedef struct { long x, y; } RJE_POINT;
	typedef struct { long cx, cy; } RJE_SIZE;
	typedef struct { uint8_t op, flags, alpha, format; } RJE_BLEND;

	typedef struct {
		unsigned int size, style;
		void *proc;
		int classExtra, windowExtra;
		void *instance, *icon, *cursor, *brush;
		const wchar_t *menu, *name;
		void *smallIcon;
	} RJE_CLASS;

	typedef struct {
		uint32_t size;
		int32_t width, height;
		uint16_t planes, bits;
		uint32_t compression, sizeImage;
		int32_t xppm, yppm;
		uint32_t used, important;
	} RJE_BITMAP;

	void *RJE_GetModuleHandle( const wchar_t *name ) __asm__( "GetModuleHandleW" );
	void *RJE_GetProcAddress( void *module, const char *name ) __asm__( "GetProcAddress" );
	int RJE_GetClassInfo( void *instance, const wchar_t *name, RJE_CLASS *info ) __asm__( "GetClassInfoExW" );
	uint16_t RJE_RegisterClass( const RJE_CLASS *info ) __asm__( "RegisterClassExW" );
	void *RJE_CreateCursor( void *instance, int x, int y, int width, int height,
		const void *andMask, const void *xorMask ) __asm__( "CreateCursor" );
	void *RJE_CreateWindow( uint32_t exStyle, const wchar_t *cls, const wchar_t *title, uint32_t style,
		int x, int y, int width, int height, void *parent, void *menu, void *instance,
		void *param ) __asm__( "CreateWindowExW" );
	int RJE_DestroyWindow( void *window ) __asm__( "DestroyWindow" );
	int RJE_SetWindowPos( void *window, void *after, int x, int y, int width, int height,
		unsigned int flags ) __asm__( "SetWindowPos" );
	int RJE_ShowWindow( void *window, int show ) __asm__( "ShowWindow" );
	int RJE_SetAffinity( void *window, uint32_t affinity ) __asm__( "SetWindowDisplayAffinity" );
	int RJE_UpdateLayered( void *window, void *screen, RJE_POINT *position, RJE_SIZE *size, void *source,
		RJE_POINT *origin, uint32_t key, RJE_BLEND *blend, uint32_t flags ) __asm__( "UpdateLayeredWindow" );
	int RJE_GetCursorPos( RJE_POINT *point ) __asm__( "GetCursorPos" );
	int RJE_SetCursorPos( int x, int y ) __asm__( "SetCursorPos" );
	void *RJE_SetCursor( void *cursor ) __asm__( "SetCursor" );
	void *RJE_SetDpiContext( void *context ) __asm__( "SetThreadDpiAwarenessContext" );
	unsigned int RJE_GetDpi( void *window ) __asm__( "GetDpiForWindow" );
	void *RJE_GetDC( void *window ) __asm__( "GetDC" );
	int RJE_ReleaseDC( void *window, void *dc ) __asm__( "ReleaseDC" );
	void *RJE_CreateDC( void *dc ) __asm__( "CreateCompatibleDC" );
	int RJE_DeleteDC( void *dc ) __asm__( "DeleteDC" );
	void *RJE_CreateDib( void *dc, const RJE_BITMAP *info, unsigned int usage, void **bits,
		void *section, uint32_t offset ) __asm__( "CreateDIBSection" );
	void *RJE_Select( void *dc, void *object ) __asm__( "SelectObject" );
	int RJE_DeleteObject( void *object ) __asm__( "DeleteObject" );
	int RJE_BitBlt( void *to, int x, int y, int width, int height, void *from, int sx, int sy,
		uint32_t operation ) __asm__( "BitBlt" );
	int RJE_GdiFlush( void ) __asm__( "GdiFlush" );
	void *RJE_CreateFont( int height, int width, int escapement, int orientation, int weight,
		uint32_t italic, uint32_t underline, uint32_t strikeOut, uint32_t charset, uint32_t output,
		uint32_t clip, uint32_t quality, uint32_t family, const wchar_t *face ) __asm__( "CreateFontW" );
	int RJE_SetBkMode( void *dc, int mode ) __asm__( "SetBkMode" );
	uint32_t RJE_SetTextColor( void *dc, uint32_t color ) __asm__( "SetTextColor" );
	unsigned int RJE_SetTextAlign( void *dc, unsigned int align ) __asm__( "SetTextAlign" );
	int RJE_TextOut( void *dc, int x, int y, const wchar_t *text, int length ) __asm__( "TextOutW" );
]] )


local C = ffi.C
local floor, ceil, min, max, sqrt = math.floor, math.ceil, math.min, math.max, math.sqrt
local band, bor, lshift, rshift = bit.band, bit.bor, bit.lshift, bit.rshift

--- What a pixel of the window is.
local CELL, LINE, BORDER, OUTER, INNER, PILL = 1, 2, 3, 4, 5, 6

--- DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
local PER_MONITOR = ffi.cast( 'void *', ffi.cast( 'intptr_t', -4 ))

--- HWND_TOPMOST
local TOPMOST = ffi.cast( 'void *', ffi.cast( 'intptr_t', -1 ))



local function wide( text )
	local buffer = ffi.new( 'wchar_t[?]', #text + 1 )

	for index = 1, #text do
		buffer[ index - 1 ] = text:byte( index )
	end

	return buffer
end



local CLASS = wide( 'RainJIT_Eyedropper' )



--- Run with physical pixels, whatever the DPI awareness of Rainmeter.
local function physical( run, ... )
	local previous = C.RJE_SetDpiContext( PER_MONITOR )
	local ok, first, second = pcall( run, ... )
	C.RJE_SetDpiContext( previous )

	if not ok then
		error( first, 0 )
	end

	return first, second
end



local function cursorPosition()
	local point = ffi.new( 'RJE_POINT' )
	C.RJE_GetCursorPos( point )

	return point.x, point.y
end



--- Register the window class once per process. Its cursor is blank.
local function registerClass( instance )
	if C.RJE_GetClassInfo( instance, CLASS, ffi.new( 'RJE_CLASS', { size = ffi.sizeof( 'RJE_CLASS' ) })) ~= 0 then
		return
	end

	local andMask, xorMask = ffi.new( 'uint8_t[128]' ), ffi.new( 'uint8_t[128]' )
	ffi.fill( andMask, 128, 0xFF )

	local info = ffi.new( 'RJE_CLASS' )
	info.size = ffi.sizeof( info )
	info.proc = C.RJE_GetProcAddress( C.RJE_GetModuleHandle( wide( 'user32.dll' )), 'DefWindowProcW' )
	info.instance = instance
	info.name = CLASS
	info.cursor = C.RJE_CreateCursor( instance, 0, 0, 32, 32, andMask, xorMask )

	assert( C.RJE_RegisterClass( info ) ~= 0, 'eyedropper: the window class was refused' )
end



--- A 32 bit image in memory that GDI can draw on. Pixels are `0xAARRGGBB`.
local function surface( screen, width, height )
	local header = ffi.new( 'RJE_BITMAP' )
	header.size = ffi.sizeof( header )
	header.width, header.height = width, -height
	header.planes, header.bits = 1, 32

	local bits = ffi.new( 'void *[1]' )
	local dc = C.RJE_CreateDC( screen )
	local bitmap = C.RJE_CreateDib( screen, header, 0, bits, nil, 0 )
	assert( bitmap ~= nil, 'eyedropper: no memory for the image' )

	return {
		dc = dc,
		bitmap = bitmap,
		previous = C.RJE_Select( dc, bitmap ),
		pixels = ffi.cast( 'int32_t *', bits[0] ),
		width = width,
		height = height
	}
end



local function free( image )
	if image then
		C.RJE_Select( image.dc, image.previous )
		C.RJE_DeleteObject( image.bitmap )
		C.RJE_DeleteDC( image.dc )
	end
end



--- Sizes and the meaning of every pixel of the window, for one DPI.
local function layout( pick, dpi )
	local options = pick.options
	local scale = dpi / 96
	local zoom = max( 2, floor( options.zoom * scale + 0.5 ))
	local diameter = max( zoom * 3, floor( options.size * scale + 0.5 ))
	local cells = ceil( diameter / zoom )

	-- an odd number of cells has one in the middle
	if cells % 2 == 0 then
		cells = cells + 1
	end

	local width = max( diameter, floor( 84 * scale ))
	local gap, label = floor( 6 * scale ), floor( 22 * scale )
	local height = diameter + gap + label
	local total = width * height

	local geometry = {
		dpi = dpi,
		scale = scale,
		zoom = zoom,
		cells = cells,
		half = ( cells - 1 ) / 2,
		width = width,
		height = height,
		cx = floor( width / 2 ),
		cy = floor( diameter / 2 ),
		labelTop = diameter + gap,
		labelHeight = label,
		kind = ffi.new( 'uint8_t[?]', total ),
		cover = ffi.new( 'uint8_t[?]', total ),
		source = ffi.new( 'int32_t[?]', total )
	}

	local radius = diameter / 2
	local border = max( 1, floor( 2 * scale + 0.5 ))
	local first = -floor( zoom / 2 )
	local pillWidth, pillRadius = floor( 74 * scale ), label / 2

	for y = 0, height - 1 do
		for x = 0, width - 1 do
			local index = y * width + x

			if y < diameter then
				local dx, dy = x + 0.5 - geometry.cx, y + 0.5 - geometry.cy
				local distance = sqrt( dx * dx + dy * dy )
				local cover = min( 1, max( 0, radius + 0.5 - distance ))

				if cover > 0 then
					local px, py = x - geometry.cx - first, y - geometry.cy - first
					local column, row = floor( px / zoom ), floor( py / zoom )
					local lx, ly = px - column * zoom, py - row * zoom
					local kind = CELL

					if distance > radius - border then
						kind = BORDER

					elseif column == 0 and row == 0 and ( lx == 0 or ly == 0 or lx == zoom - 1 or ly == zoom - 1 ) then
						kind = OUTER

					elseif column == 0 and row == 0 and zoom >= 5
					and ( lx == 1 or ly == 1 or lx == zoom - 2 or ly == zoom - 2 ) then
						kind = INNER

					elseif options.grid == 'lines' and ( lx == 0 or ly == 0 ) then
						kind = LINE

					elseif options.grid == 'dots' and lx == 0 and ly == 0 then
						kind = LINE
					end

					local half = geometry.half
					column = max( -half, min( half, column ))
					row = max( -half, min( half, row ))

					geometry.kind[ index ] = kind
					geometry.cover[ index ] = floor( cover * 255 + 0.5 )
					geometry.source[ index ] = ( row + half ) * cells + column + half
				end

			elseif y >= geometry.labelTop then
				-- rounded ends of the label
				local dx = max( 0, math.abs( x + 0.5 - geometry.cx ) - ( pillWidth / 2 - pillRadius ))
				local dy = y + 0.5 - ( geometry.labelTop + pillRadius )
				local cover = min( 1, max( 0, pillRadius + 0.5 - sqrt( dx * dx + dy * dy )))

				if cover > 0 then
					geometry.kind[ index ] = PILL
					geometry.cover[ index ] = floor( cover * 255 + 0.5 )
				end
			end
		end
	end

	return geometry
end



local function release( pick )
	free( pick.window_image )
	free( pick.capture )
	free( pick.pixel )
	pick.window_image, pick.capture, pick.pixel = nil, nil, nil

	if pick.font then
		C.RJE_DeleteObject( pick.font )
		pick.font = nil
	end
end



--- Build the images for the DPI of the monitor the window is on.
local function rebuild( pick, dpi )
	release( pick )

	local geometry = layout( pick, dpi )
	pick.geometry = geometry
	pick.window_image = surface( pick.screen, geometry.width, geometry.height )
	pick.capture = surface( pick.screen, geometry.cells, geometry.cells )
	pick.pixel = surface( pick.screen, 1, 1 )

	-- Segoe UI, grayscale antialiasing
	pick.font = C.RJE_CreateFont( -floor( 13 * geometry.scale + 0.5 ), 0, 0, 0, 600, 0, 0, 0, 1, 0, 0, 4, 0,
		wide( 'Segoe UI' ))
	C.RJE_Select( pick.window_image.dc, pick.font )
end



--- Copy a square of the screen into an image.
local function grab( pick, image, x, y )
	-- SRCCOPY with CAPTUREBLT, so layered windows are included
	C.RJE_BitBlt( image.dc, 0, 0, image.width, image.height, pick.screen, x, y, 0x40CC0020 )
	C.RJE_GdiFlush()
end



local function channels( color )
	return band( rshift( color, 16 ), 255 ), band( rshift( color, 8 ), 255 ), band( color, 255 )
end



--- Premultiplied `0xAARRGGBB`, as a layered window wants it.
local function pack( r, g, b, alpha )
	if alpha < 255 then
		local factor = alpha / 255
		r, g, b = floor( r * factor ), floor( g * factor ), floor( b * factor )
	end

	return bor( lshift( alpha, 24 ), lshift( r, 16 ), lshift( g, 8 ), b )
end



local function draw( pick, x, y )
	local geometry, image = pick.geometry, pick.window_image
	local source, pixels = pick.capture.pixels, image.pixels
	local kind, cover, from = geometry.kind, geometry.cover, geometry.source

	grab( pick, pick.capture, x - geometry.half, y - geometry.half )

	-- the border takes the color under the cursor, darker or lighter
	local center = source[ geometry.half * geometry.cells + geometry.half ]
	local edgeR, edgeG, edgeB = cor.outline( channels( center ))

	for index = 0, geometry.width * geometry.height - 1 do
		local what, alpha = kind[ index ], cover[ index ]
		local r, g, b = 0, 0, 0

		if what == CELL or what == LINE then
			r, g, b = channels( source[ from[ index ]] )

			if what == LINE then
				r, g, b = rshift( r + 128, 1 ), rshift( g + 128, 1 ), rshift( b + 128, 1 )
			end

		elseif what == BORDER then
			r, g, b = edgeR, edgeG, edgeB

		elseif what == OUTER then
			r, g, b = 255, 255, 255

		elseif what == PILL then
			r, g, b = 32, 32, 36
		end

		pixels[ index ] = alpha == 0 and 0 or pack( r, g, b, alpha )
	end

	local text = string.format( '#%02X%02X%02X', channels( center ))

	-- white text, centered
	C.RJE_SetBkMode( image.dc, 1 )
	C.RJE_SetTextColor( image.dc, 0xFFFFFF )
	C.RJE_SetTextAlign( image.dc, 6 )
	C.RJE_TextOut( image.dc, geometry.cx, geometry.labelTop + floor( 3 * geometry.scale ), wide( text ), #text )
	C.RJE_GdiFlush()

	-- GDI text clears the alpha of the pixels it writes
	for index = geometry.labelTop * geometry.width, geometry.width * geometry.height - 1 do
		if cover[ index ] > 0 then
			pixels[ index ] = bor( band( pixels[ index ], 0xFFFFFF ), lshift( cover[ index ], 24 ))
		end
	end

	-- on the cursor, or beside the area being read when Windows cannot hide the
	-- window from the capture
	local position = ffi.new( 'RJE_POINT', x - geometry.cx, y - geometry.cy )

	if not pick.excluded then
		position.x, position.y = x + geometry.half + 8, y + geometry.half + 8
	end

	C.RJE_UpdateLayered( pick.window, pick.screen, position,
		ffi.new( 'RJE_SIZE', geometry.width, geometry.height ), image.dc,
		ffi.new( 'RJE_POINT' ), 0, ffi.new( 'RJE_BLEND', 0, 0, 255, 1 ), 2 )
end



--- Put the window above the others, including skins kept always on top.
local function raise( pick )
	-- no size, no move, no activation
	C.RJE_SetWindowPos( pick.window, TOPMOST, 0, 0, 0, 0, 0x13 )
end



--- One frame: follow the cursor. The screen is read again when the cursor moved
-- or every tenth of a second, as each read waits about 10 ms.
local function follow( pick )
	-- Rainmeter raises its own topmost skins from time to time; they share the
	-- thread of this window, so the cursor can be hidden over them as well
	raise( pick )

	if pick.excluded then
		C.RJE_SetCursor( nil )
	end

	local x, y = cursorPosition()
	local now = os.clock()

	if x == pick.x and y == pick.y and now - pick.drawn < 0.1 then
		return
	end

	local dpi = C.RJE_GetDpi( pick.window )

	if dpi > 0 and dpi ~= pick.geometry.dpi then
		rebuild( pick, dpi )
	end

	pick.x, pick.y, pick.drawn = x, y, now
	draw( pick, x, y )
end



--- Release the window and the images. Calls nothing of the plugin, as it also
-- runs while the Lua state closes.
local function destroy( pick )
	release( pick )

	if pick.window then
		C.RJE_DestroyWindow( pick.window )
		pick.window = nil
	end

	if pick.screen then
		C.RJE_ReleaseDC( nil, pick.screen )
		pick.screen = nil
	end
end



local function create( pick )
	local instance = C.RJE_GetModuleHandle( nil )
	registerClass( instance )

	local x, y = cursorPosition()
	pick.screen = C.RJE_GetDC( nil )

	-- layered, topmost, tool window, never activated; a popup
	pick.window = C.RJE_CreateWindow( bor( 0x80000, 0x8, 0x80, 0x08000000 ), CLASS, CLASS, 0x80000000,
		x, y, 1, 1, nil, nil, instance, nil )
	assert( pick.window ~= nil, 'eyedropper: the window was refused' )

	-- WDA_EXCLUDEFROMCAPTURE, Windows 10 2004 or newer
	pick.excluded = C.RJE_SetAffinity( pick.window, 0x11 ) ~= 0

	rebuild( pick, C.RJE_GetDpi( pick.window ))

	pick.x, pick.y, pick.drawn = x, y, os.clock()
	draw( pick, x, y )
	C.RJE_ShowWindow( pick.window, 4 )
	raise( pick )
end



--- The pick in progress.
local current



--- Close the magnifier and answer. Must not run inside a hotkey callback.
--
-- @param (table) pick - The pick to end.
-- @param (number) [x] - Screen position of the chosen pixel. `nil` cancels.
-- @param (number) [y] - Screen position of the chosen pixel.
local function finish( pick, x, y )
	if current ~= pick then
		return
	end

	current = nil

	if pick.clock then pick.clock:delete() end
	if pick.mouse then pick.mouse:remove() end
	if pick.keyboard then pick.keyboard:remove() end

	local r, g, b

	if x then
		r, g, b = channels( physical( function()
			grab( pick, pick.pixel, x, y )
			return pick.pixel.pixels[0]
		end ))
	end

	ffi.gc( pick.guard, nil )
	destroy( pick )

	pick.callback( r, g, b )
end



--- Ask for the end of the pick from a hotkey callback.
local function schedule( pick, x, y )
	if not pick.ending then
		pick.ending = true

		timer.after( 1, function()
			finish( pick, x, y )
		end ):play()
	end
end



local MOVES = {
	VK_LEFT  = { -1, 0 },
	VK_RIGHT = { 1, 0 },
	VK_UP    = { 0, -1 },
	VK_DOWN  = { 0, 1 }
}



local function listen( pick )
	-- returning `false` keeps the input away from the program under the cursor
	pick.mouse = assert( hotkey.mouse({
		button = { 'left', 'right' },
		on = { 'press', 'release' },
		focus = false,
		callback = function( event )
			if event.type == 'press' then
				pick.pressed = event.button

				if event.button == 'left' then
					pick.chosenX, pick.chosenY = physical( cursorPosition )
				end

			-- the release of the click that opened the magnifier passes
			elseif pick.pressed ~= event.button then
				return
			elseif event.button == 'left' then
				schedule( pick, pick.chosenX, pick.chosenY )
			else
				schedule( pick )
			end

			return false
		end
	}))

	pick.keyboard = assert( hotkey.keyboard({
		vk = { 'ESCAPE', 'LEFT', 'UP', 'RIGHT', 'DOWN' },
		focus = false,
		callback = function( event )
			if event.type == 'press' then
				local move = MOVES[ event.vk ]

				if move then
					physical( function()
						local x, y = cursorPosition()
						C.RJE_SetCursorPos( x + move[1], y + move[2] )
					end )
				else
					schedule( pick )
				end
			end

			return false
		end
	}))
end



--- Open the magnifier.
--
-- @param (function) callback - Called once with `r, g, b` of the chosen pixel,
--   or with nothing when cancelled.
-- @param (table) [options] - Look of the magnifier.
-- @param (number) [options.size=132] - Diameter of the circle, in pixels at
--   100% Windows scale.
-- @param (number) [options.zoom=12] - Size of each enlarged pixel.
-- @param (string) [options.grid="lines"] - `"lines"`, `"dots"` or `"none"`.
-- @return (boolean) `false` when a pick is already in progress.
--
-- @usage eyedropper.pick( done, { size = 180, zoom = 18, grid = 'dots' })
local function pick( callback, options )
	assert( type( callback ) == 'function', 'eyedropper: the callback is missing' )

	if current then
		return false
	end

	options = options or {}

	local session = {
		callback = callback,
		options = {
			size = tonumber( options.size ) or 132,
			zoom = tonumber( options.zoom ) or 12,
			grid = options.grid or 'lines'
		}
	}

	-- runs when the skin is refreshed or closed with the magnifier open
	session.guard = ffi.gc( ffi.new( 'int[1]' ), function()
		destroy( session )
	end )

	local ok, message = pcall( function()
		physical( create, session )
		listen( session )
	end )

	if not ok then
		if session.mouse then session.mouse:remove() end
		ffi.gc( session.guard, nil )
		destroy( session )
		error( message, 2 )
	end

	current = session
	session.clock = timer.every( 16, function()
		local fine, problem = pcall( physical, follow, session )

		if not fine then
			print( 'eyedropper: ' .. tostring( problem ))
			finish( session )
			return false
		end
	end ):play()

	return true
end



--- Close the magnifier without choosing. The callback gets nothing.
--
-- @usage eyedropper.cancel()
local function cancel()
	if current then
		finish( current )
	end
end



return {
	pick = pick,
	cancel = cancel
}
