--- Slideshow of wallpapers from uhdpaper.com.
-- The site has no API. It runs on Blogger, so the posts are read from its JSON
-- feed, and the image of each post is taken from the post HTML.
--
-- Only the preview images are downloaded. The full sizes are protected against
-- direct download and are meant to be saved from the post page, which the
-- double click opens.
--
-- @author F4Jonatas
-- @license GPL v2.0 License


local html   = require( 'html' )
local depot  = require( 'depot' )
local meter  = require( 'meter' )
local anima  = require( 'meter.animate' )
local glass  = require( 'glass' )
local fetch  = require( 'fetch.utils' )
local msgbox = require( 'winapi.msgbox' )
local menu   = require( 'menu.popupmenu' )


local HEIGHT = rain:var( 'HEIGHT' )
local WIDTH  = rain:var( 'WIDTH'  )

local FEED_URL = 'https://www.uhdpaper.com/feeds/posts/default'
local MAX_PIC  = 20

-- The feed is untrusted: only these addresses are downloaded or opened
local IMAGE_URL = '^https://img%.uhdpaper%.com/wallpaper/'
local POST_URL  = '^https://www%.uhdpaper%.com/[%w%-%._/]+%.html$'

-- Highest `start-index` of the random order, until the feed tells a better one
local DEFAULT_CEILING = 1000

local dp         = depot()
local thumbs     = {}
local pending    = {} -- wallpapers waiting for their downloads
local fetching   = 'stopped'
local actualPic  = 1
local nextPic    = 0
local totalPic   = 0
local aDuration  = dp:get( 'animation-duration', 1500 )
local aFunc      = dp:get( 'animation-function', 'OutExpo' )
local tok        = dp:get( 'animation-delay', 2200 )
local effect     = dp:get( 'animation-effect', 'zoomfade' ):lower()
local tik        = 0
local reload     = 40000
local upgradable = false
local ceiling    = DEFAULT_CEILING

local settings = {
	query = dp:get( 'query', '', true ),
	order = dp:get( 'order', 'random' ),
	nsfw  = dp:get( 'nsfw', false )
}

math.randomseed( os.time() )



local animaEffect = {
	slideup = {
		{ -- front
			from = { translateY = 0 },
			to   = { translateY = -HEIGHT }
		},
		{ -- cover
			from = { translateY = HEIGHT },
			to   = { translateY = 0 }
		}
	},

	slideleft = {
		{ -- front
			from = { translateX = 0 },
			to   = { translateX = -WIDTH }
		},
		{ -- cover
			from = { translateX = WIDTH },
			to   = { translateX = 0 }
		}
	},

	zoomfade = {
		{ -- front
			from = { opacity = 255, scale = 1 },
			to   = { opacity = 0  , scale = 1.5 }
		},
		{ -- cover
			from = { opacity = 150, scale = 1.2 },
			to   = { opacity = 255, scale = 1 }
		}
	},


	resolution = {
		from = { fontalpha = 255, translateX = 0 },
		to   = { fontalpha = 0,   translateX  = 10 }
	}
}



-- Forward declaration
local upgrade


--- Lock the whole skin after an unrecoverable failure.
-- The slideshow and the mouse actions stop until the skin is refreshed.
-- @param (string) message - Reason, written to the Rainmeter log
local function halt( message )
	fetching = 'failed'
	print.error( '[uhdwallpaper] ' .. message )
end



-- Apply a acrylic effect
if dp:get( 'glass', true ) then
	glass( rain.hwnd, { effect  = 'acrylic', corners = 'round' })
end



local front = meter( 'image-front' )
local cover = meter( 'image-cover' )
local restn = meter( 'resolution' )

restn.anima = anima( restn, aDuration / 2, aFunc )
	:from( animaEffect.resolution.from )
	:to( animaEffect.resolution.to )
	:create()

front.anima = anima( front, aDuration, aFunc )
	:from( animaEffect[ effect ][1].from )
	:to( animaEffect[ effect ][1].to )
	:create()

cover.anima = anima( cover, aDuration, aFunc )
	:from( animaEffect[ effect ][2].from )
	:to( animaEffect[ effect ][2].to )
	:create()




function rain:init()
	upgrade()
end



-- @param (number) au - Accumulated Updates
-- @param (number) dt - Delta Time
function rain:update( au, dt )
	if fetching ~= 'done' then return end


	-- make animation
	if tik >= tok then
		anima.updateAll( 1000 * dt )
	end


	tik = tik + 1

	if anima.finished() then
		actualPic = actualPic % totalPic + 1
		nextPic   = actualPic % totalPic + 1
		tik       = 0

		-- change pictures for next step
		front:image(('thumb%02d'):format( actualPic )):update()
		cover:image(('thumb%02d'):format( nextPic )):update()

		front.anima:restart()
		cover.anima:restart()
		restn.anima:reverse()


		-- update thumbs
		if upgradable then
			upgradable = false
			upgrade()
		end


		-- The animation for meter[resolution] finishes first, and I change the fade.
		-- Then, the animation for meter[image-front] will finish, and the other 'if' will reverse the fade again.
		elseif restn.anima.playState == 'finished' then
			restn:text( thumbs[ nextPic ].quality ):update()
			restn.anima:reverse()
	end


	-- update database
	if math.fmod( au, reload ) == 0 then
		upgradable = true
	end
end




--- Single callback for all downloads.
-- Only the downloaded pictures are kept, so `thumbNN.png` always matches
-- `thumbs[ NN ]`.
-- @param (table) list - All responses, in the same order as `pending`
local promise = fetch.promiseAll( function( list )
	local downloads = {}

	for index, response in ipairs( list ) do
		-- a blocked download answers with an HTML page and status 200
		local kind = response.ok and response:headers()[ 'content-type' ] or ''

		if kind:find( '^image/' ) and response:text() ~= '' then
			downloads[ #downloads + 1 ] = { response = response, data = pending[ index ] }

		else
			print.warn(('[uhdwallpaper] download failed: %s (status %d) %s'):format(
				pending[ index ].image, response.status, response.error
			))
		end
	end


	local saved = {}

	-- A transition needs two pictures. With fewer, nothing is overwritten
	if #downloads >= 2 then
		local filePath = '#CURRENTPATH#/downloadfile/thumb%02d.png'

		for _, item in ipairs( downloads ) do
			local ok, message = item.response:save( filePath:format( #saved + 1 ))

			if ok then
				saved[ #saved + 1 ] = item.data

			else
				print.warn(('[uhdwallpaper] could not save: %s %s'):format( item.data.image, message ))
			end
		end
	end


	if #saved < 2 then
		-- There is no previous set, or a partial save already overwrote it
		if #thumbs == 0 or #saved > 0 then
			return halt( 'not enough pictures for the slideshow' )
		end

		print.warn( '[uhdwallpaper] keeping the previous pictures' )
		fetching = 'done'
		return
	end


	thumbs    = saved
	totalPic  = #saved
	actualPic = 1
	nextPic   = 2
	tik       = 0

	-- forced, as the file names are the same of the previous set
	front:image( 'thumb01' ):update( true )
	cover:image( 'thumb02' ):update( true )

	front.anima:restart()
	cover.anima:restart()

	fetching = 'done'

	dp:set( 'wall-url', thumbs[1].url )
	restn:text( thumbs[1].quality ):update()
end )




--- Turn a feed entry into a wallpaper.
-- @param (table) entry - Post of the feed
-- @return (table|nil) `{ url, image, quality }`, or `nil` when the post is
--   hidden or has no usable address
local function parseEntry( entry )
	local labels = {}

	for _, label in ipairs( entry.category or {} ) do
		labels[ label.term ] = true
	end

	if labels.NSFW and not settings.nsfw then return end


	local document = entry.content and html.parse( entry.content[ '$t' ])
	local image    = document and document:find( 'img' ):attr( 'src' )

	if not image or not image:find( IMAGE_URL ) then return end


	for _, link in ipairs( entry.link or {} ) do
		if link.rel == 'alternate' and link.href:find( POST_URL ) then
			return {
				url     = link.href,
				image   = image .. '-preview.jpg?dl',
				quality = labels[ '8K-Wallpaper' ] and '8K' or labels[ '4K-Wallpaper' ] and '4K' or ''
			}
		end
	end
end



--- Read one page of the feed.
-- @param (number) start - Position of the first post, counting from 1
-- @return (table|nil) Wallpapers of the page, `nil` when the request failed
-- @return (number|string) Total of posts told by the feed, or the failure reason
local function readFeed( start )
	local url = fetch.url( FEED_URL )
	url.query.alt              = 'json'
	url.query.q                = settings.query
	url.query[ 'max-results' ] = MAX_PIC
	url.query[ 'start-index' ] = start

	-- Request sync method
	local response = fetch( url.href )

	if not response.ok then
		return nil, ('status %d %s'):format( response.status, response.error )
	end


	local result = response:json()

	if not result or type( result.feed ) ~= 'table' then
		return nil, 'unexpected answer'
	end


	local list = {}

	-- `entry` is absent when there are no results
	for _, entry in ipairs( result.feed.entry or {} ) do
		list[ #list + 1 ] = parseEntry( entry )
	end

	local total = result.feed[ 'openSearch$totalResults' ]

	return list, total and tonumber( total[ '$t' ]) or 0
end



upgrade = function()
	fetching = 'working'

	local start = settings.order == 'random' and math.random( 1, ceiling ) or 1
	local list, detail = readFeed( start )

	-- Past the end of the results: narrow the range and show the first page
	if list and #list < 2 and start > 1 then
		ceiling = math.max( 1, math.floor( start / 2 ))
		list, detail = readFeed( 1 )
	end


	if not list then
		return halt( 'search failed: ' .. detail )
	end

	if #list == 0 then
		return halt( 'search returned no wallpapers' )
	end


	-- Without a search term, the total is the number of posts of the site.
	-- With one, the feed only tells the size of the page
	if settings.query == '' and detail > MAX_PIC then
		ceiling = detail - MAX_PIC
	end


	pending = list

	for _, item in ipairs( list ) do
		-- some image addresses have spaces
		promise( item.image, { onlyASCII = true })
	end
end



function doubleClick()
	if fetching == 'failed' then return end

	-- read before the dialog, the slideshow goes on while it is open
	local address = thumbs[ actualPic ]
		and thumbs[ actualPic ].url
		or  dp:get( 'wall-url', 'https://www.uhdpaper.com' )

	if msgbox( 'Do you want to open the image link?' ) == 6 then
		rain:bang( address )
	end
end




-- `name` is shown in the menu, `query` is the search sent to the feed
local CATEGORIES = {
	{ name = 'All',    query = ''           },
	{ name = 'Anime',  query = 'Anime'      },
	{ name = 'Game',   query = 'Video Game' },
	{ name = 'Movie',  query = 'Movie'      },
	{ name = 'Series', query = 'TV Series'  },
	{ name = 'Nature', query = 'Nature'     },
	{ name = 'Space',  query = 'Space'      }
}

local ORDERS = {
	{ name = 'Random', value = 'random' },
	{ name = 'Latest', value = 'latest' }
}


local function setQuery( query )
	settings.query = query
	ceiling = DEFAULT_CEILING

	if query == '' then
		dp:remove( 'query' )
	else
		dp:set( 'query', query )
	end
end


local function setOrder( order )
	settings.order = order
	dp:set( 'order', order )
end


local function toggleNsfw()
	settings.nsfw = not settings.nsfw
	dp:set( 'nsfw', settings.nsfw )
end




function openMenu()
	if fetching == 'failed' then return end

	local menuCategory = menu()

	for _, category in ipairs( CATEGORIES ) do
		menuCategory:add(
			category.name .. '\t\t' .. ( settings.query == category.query and '◉' or '○' ),
			function() setQuery( category.query ) end
		)
	end


	local menuOrder = menu()

	for _, order in ipairs( ORDERS ) do
		menuOrder:add(
			order.name .. '\t\t' .. ( settings.order == order.value and '◉' or '○' ),
			function() setOrder( order.value ) end
		)
	end


	menu( rain.hwnd )
		:add( 'Copy Wallpaper URL', function()
			if not thumbs[ actualPic ] then return end
			rain:bang( '!setClip', thumbs[ actualPic ].url )
		end)

		:add( '---' )
		:add( 'Settings' )

		:sub(
			menu()
				:sub( menuCategory, 'Category' )
				:sub( menuOrder,    'Order'    )
				:add( 'NSFW\t\t' .. ( settings.nsfw and '☑' or '☐' ), toggleNsfw )
		, 'Filters' )

		:add( '---' )
		:add( 'Restart Skin', function() rain:bang( '!refresh'  ) end )
		:add( 'Default Menu', function() rain:bang( '!skinMenu' ) end )
		:show()
end
