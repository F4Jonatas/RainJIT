--- UHD Wallpaper provider (uhdpaper.com).
-- The site has no API. It runs on Blogger, so the posts are read from its JSON
-- feed, and the image of each post is taken from the post HTML.
--
-- Only the preview images are downloaded. The full sizes are protected against
-- direct download and are meant to be saved from the post page.
--
-- Settings are kept in the `uhdpaper` group of the depot.
--
-- @module providers.uhdpaper
-- @author F4Jonatas
-- @license GPL v2.0 License


local html  = require( 'html' )
local depot = require( 'depot' )
local fetch = require( 'fetch.utils' )
local menu  = require( 'menu.popupmenu' )


local M = {
	name  = 'uhdpaper',
	title = 'UHD Wallpaper'
}


local FEED_URL = 'https://www.uhdpaper.com/feeds/posts/default'

-- The feed is untrusted: only these addresses are downloaded or opened
local IMAGE_URL = '^https://img%.uhdpaper%.com/wallpaper/'
local POST_URL  = '^https://www%.uhdpaper%.com/[%w%-%._/]+%.html$'

-- Highest `start-index` of the random order, until the feed tells a better one
local DEFAULT_CEILING = 1000


local dp      = depot({ group = M.name })
local ceiling = DEFAULT_CEILING

local settings = {
	query = dp:get( 'query', '', true ),
	order = dp:get( 'order', 'random' ),
	nsfw  = dp:get( 'nsfw', false )
}

math.randomseed( os.time() )



--- Turn a feed entry into a wallpaper.
-- @param (table) entry - Post of the feed
-- @return (table|nil) `{ url, image, label, title, info }`, or `nil` when the
--   post is hidden or has no usable address
local function parseEntry( entry )
	local labels     = {}
	local categories = {}

	for _, label in ipairs( entry.category or {} ) do
		labels[ label.term ] = true

		-- the quality and the NSFW mark are not categories
		if label.term ~= 'NSFW' and not label.term:find( 'K%-Wallpaper$' ) then
			categories[ #categories + 1 ] = ( label.term:gsub( '%-', ' ' ))
		end
	end

	if labels.NSFW and not settings.nsfw then return end


	local document = entry.content and html.parse( entry.content[ '$t' ])
	local image    = document and document:find( 'img' ):attr( 'src' )

	if not image or not image:find( IMAGE_URL ) then return end


	for _, link in ipairs( entry.link or {} ) do
		if link.rel == 'alternate' and link.href:find( POST_URL ) then
			local quality = labels[ '8K-Wallpaper' ] and '8K' or labels[ '4K-Wallpaper' ] and '4K' or ''

			-- no `full`: the original size is only saved from the post page
			return {
				url   = link.href,
				image = image .. '-preview.jpg?dl',
				label = quality,
				title = entry.title and entry.title[ '$t' ],
				info  = {
					{ 'Quality',    quality },
					{ 'Categories', table.concat( categories, ', ', 1, math.min( #categories, 6 )) },
					{ 'Date',       entry.published and entry.published[ '$t' ]:sub( 1, 10 ) or '' }
				}
			}
		end
	end
end



--- Read one page of the feed.
-- @param (number) start - Position of the first post, counting from 1
-- @param (number) limit - Size of the page
-- @return (table|nil) Wallpapers of the page, `nil` when the request failed
-- @return (number|string) Total of posts told by the feed, or the failure reason
local function readFeed( start, limit )
	local url = fetch.url( FEED_URL )
	url.query.alt              = 'json'
	url.query.q                = settings.query
	url.query[ 'max-results' ] = limit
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



--- Search wallpapers with the current filters.
-- The random order shows a block of posts from a random position.
--
-- @param (number) limit - Maximum of wallpapers
-- @return (table|nil) List of `{ url, image, label }`, `nil` on failure
-- @return (string) Failure reason, when the first value is `nil`
--
-- @usage local list, reason = uhdpaper.search( 20 )
function M.search( limit )
	local start = settings.order == 'random' and math.random( 1, ceiling ) or 1
	local list, detail = readFeed( start, limit )

	-- Past the end of the results: narrow the range and show the first page
	if list and #list < 2 and start > 1 then
		ceiling = math.max( 1, math.floor( start / 2 ))
		list, detail = readFeed( 1, limit )
	end

	if not list then
		return nil, detail
	end


	-- Without a search term, the total is the number of posts of the site.
	-- With one, the feed only tells the size of the page
	if settings.query == '' and detail > limit then
		ceiling = detail - limit
	end

	return list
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



--- Build the menu with the filters of this provider.
-- A new menu is needed each time, as it is destroyed after being shown.
--
-- @return (table) Menu of `menu.popupmenu`
--
-- @usage menu( rain.hwnd ):sub( uhdpaper.menu(), 'Filters' ):show()
function M.menu()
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


	return menu()
		:sub( menuCategory, 'Category' )
		:sub( menuOrder,    'Order'    )
		:add( 'NSFW\t\t' .. ( settings.nsfw and '☑' or '☐' ), toggleNsfw )
end


return M
