
local depot   = require( 'depot' )
local meter   = require( 'meter' )
local animate = require( 'meter.animate' )
local fetch   = require( 'fetch' )
local glass   = require( 'glass' )
local trident = require( 'webview.trident'  )
local json    = require( 'json' )
local skins   = require( 'skins' )
local datasets = require( 'datasets' )


local HEIGHT = rain:var( 'HEIGHT' )
local WIDTH  = rain:var( 'WIDTH'  )
local MTOP   = rain:var( 'MARGIN_TOP'  )
local DARK   = glass.isDark()


local dp     = depot()
-- https://forum.rainmeter.net/viewtopic.php?p=247093&sid=05583098ba073a95c7b3008ff9f4f2c6#p247093


-- Zooms the whole page once: the body keeps the 100% size (`%d` = base width)
-- and is enlarged to fill the window. It is positioned so that absolutely
-- positioned elements, such as the side panel, are zoomed with it.
local PAGE_ZOOM = [[
	(function() {
		var page = document.documentElement, body = document.body;
		if ( window.pageZoomed || !page.clientWidth ) return;
		window.pageZoomed = true;

		var zoom = page.clientWidth / %d;
		body.style.position = 'relative';
		body.style.overflow = 'hidden';
		body.style.width    = Math.round( page.clientWidth / zoom ) + 'px';
		body.style.height   = Math.round( page.clientHeight / zoom ) + 'px';
		body.style.zoom     = zoom;
	})();
]]


local browser     -- current webview
local page        -- the same, once its page can receive data
local viewScale   -- scale used to create it



--- Returns the effective skin scale (DPI x zoom).
-- @return (number) Scale, `1` when unavailable.
local function skinScale()
	return rain:scale() or 1
end



--- Converts skin units to screen pixels.
-- @param (number) value - Value in skin units.
-- @return (number) Rounded value.
local function px( value )
	return math.floor( value * viewScale + 0.5 )
end



-- Sidebar items the page can ask for: the function of the page that shows the
-- data of each one.
local SHOW = { list = 'render', datasets = 'datasets', download = 'download' }

-- Each item is read once and kept until the skin is reloaded.
local cache   = {} -- by item: the data, as sent to the page
local reading = {} -- items being read
local found        -- result of the scan of the skins
local configs = {} -- the same by config: the folders the page may ask to open



--- Hands data to the page, when there is one ready.
-- @param (string) name - Key of `SHOW`.
-- @param (string) data - JSON.
local function deliver( name, data )
	if page then
		page:execScript( 'bundle.'.. SHOW[ name ] ..'('.. data ..')' )
	end
end



--- Reads the data of an item, keeps it and hands it to the page, which shows an
-- error when it receives `null`. A failed read is not kept, so the next request
-- tries again.
-- @param (string) name - Key of `SHOW`.
-- @param (function) read - Returns the list of the item.
local function store( name, read )
	local ok, result = pcall( read )
	local data, err

	reading[ name ] = nil

	if ok then
		data, err = json.encode( json.array( result ), { escapeUnicode = true })
	else
		err = result
	end

	if data then
		cache[ name ] = data
	else
		print.error( SHOW[ name ] ..' not read: '.. tostring( err ))
	end

	deliver( name, data or 'null' )
end



-- Items that can be downloaded, published by the community catalog.
local CATALOG = 'https://raw.githubusercontent.com/F4Jonatas/RainJIT/catalog/catalog.json'


-- Addresses of the page that may be opened. Spaces, quotes and backslashes are
-- left out, so the address is never read as more than one command.
local WEB_URL = '^https://[^%s"\'<>\\]+$'



-- How each item is read. Every one ends in `store`.
local READERS = {}


function READERS.list()
	skins.scan( function( list, err )
		found, configs = list, {}

		for _, skin in ipairs( list or {}) do
			configs[ skin.config ] = true
		end

		store( 'list', function() return assert( list, err ) end )
	end )
end


function READERS.datasets()
	store( 'datasets', function()
		return datasets.list( assert( found, 'the skins were not read' ))
	end )
end


function READERS.download()
	fetch.async( CATALOG ):send( function( request, response )
		store( 'download', function()
			assert( response.ok, 'status '.. response.status ..' '.. response.error )
			local catalog = assert( response:json())
			assert( type( catalog.items ) == 'table', 'the catalog has no items' )

			return catalog.items
		end )
	end )
end



--- Answers with the kept data of an item, or reads it first.
-- @param (string) name - Key of `SHOW`.
local function request( name )
	if cache[ name ] then
		deliver( name, cache[ name ])

	elseif not reading[ name ] then
		reading[ name ] = true
		READERS[ name ]()
	end
end



--- Creates the webview sized for the current scale.
local function createBrowser()
	viewScale = skinScale()
	page      = nil

	browser = trident.create({
		url          = './web/index.html',
		width        = px( WIDTH ) - 2,
		height       = px( HEIGHT - MTOP ),
		left         = 1,
		cornerRadius = px( 12 ),
		top          = px( MTOP ),
		sanitize     = false,
		contextMenu  = false,
		theme        = 'dark',
		data         = { skinzoom = viewScale },

		callback = function( self, event )
			if event.type == 'documentcomplete' then
				self:execScript( PAGE_ZOOM:format( WIDTH - 2 ))
				page = self

				-- A recreated webview gets what was already read.
				for name, data in pairs( cache ) do
					deliver( name, data )
				end

			elseif event.type == 'external' and event.name == 'folder' then
				if configs[ event.data ] then
					rain:bang( '"'.. rain:var( 'SKINSPATH' ) .. event.data ..'\\"' )
				end

			elseif event.type == 'external' and SHOW[ event.name ] then
				request( event.name )

			elseif event.type == 'navigate' then
				local url = tostring( event.data )

				if url:match( WEB_URL ) then rain:bang( url ) end

				return false -- links open in the default browser, never in the page
			end
		end
	})
end

createBrowser()




if dp:get( 'glass', true ) then
	glass( rain.hwnd, { effect  = 'acrylic', corners = 'round' })
end






--- Types the title, in the place where the complete text sits.
local function typeTitle()
	local title = meter( 'title' )
	local icon  = meter( 'icon' )
	local text  = title:text()

	title:option( 'hidden', 0 )
	icon:option( 'hidden', 0 )

	-- Both are placed by their own width, known only after a first update. The
	-- title is measured complete and kept there, so it does not move while typed
	title:update()
	title:update()
	icon:update()
	icon:update()
	title:option( 'x', rain:var( '[&title:X]' ))

	animate( title )
		:from({ text = '' })
		:to({ text = text })
		:scramble( 2, 150 )
		:play()
end



--- The page shows only `Loading...` until the reading started here ends.
function rain:init()
	typeTitle()
	request( 'list' )
	request( 'download' )

	-- local title = meter( 'title' )
	-- title:inline( 5, 'size', rain:formula( title:option( 'fontSize' )) - 2 )
	-- upgrade()
end


--- Periodic callback: follows the skin zoom.
function rain:update( au, dt )
	if skinScale() ~= viewScale then
		browser:quit()
		createBrowser()
	end
end


