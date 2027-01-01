--- Wallhaven wallpaper provider.
-- Uses the official API. Settings are kept in the `wallhaven` group of the
-- depot.
--
-- @module providers.wallhaven
-- @author F4Jonatas
-- @license GPL v2.0 License
-- @see https://wallhaven.cc/help/api


local depot = require( 'depot' )
local fetch = require( 'fetch.utils' )
local menu  = require( 'menu.popupmenu' )


local M = {
	name  = 'wallhaven',
	title = 'Wallhaven'
}


local dp = depot({ group = M.name })


-- The entire URL string can be concatenated with the parameters,
-- but I prefer to use a parser to avoid empty parameters, which can corrupt the request.
local url = fetch.url( 'https://wallhaven.cc/api/v1/search' )
url.query.apikey      = dp:get( 'apikey'      )
url.query.atleast     = dp:get( 'atleast'     )
url.query.colors      = dp:get( 'colors'      )
url.query.page        = dp:get( 'page'        )
url.query.ratios      = dp:get( 'ratios'      )
url.query.resolutions = dp:get( 'resolutions' )
url.query.seed        = dp:get( 'seed'        )
url.query.topRange    = dp:get( 'topRange'    )
url.query.categories  = dp:get( 'categories', '111', true )
url.query.order       = dp:get( 'order'   , 'desc'      )
url.query.purity      = dp:get( 'purity'  , '100', true )
url.query.sorting     = dp:get( 'sorting' , 'random'    )
url.query.q           = fetch.url.raw( dp:get( 'query' ))



local PURITY = { sfw = 'SFW', sketchy = 'Sketchy', nsfw = 'NSFW' }


--- Details of a wallpaper, for the tooltip of the skin.
-- @param (table) item - Wallpaper of the API
-- @return (table) Rows of `{ name, value }`, an empty value is not shown
local function details( item )
	local file = ''

	if item.file_type and tonumber( item.file_size ) then
		file = ('%s · %.1f MB'):format(
			item.file_type:gsub( '^image/', '' ):upper(), item.file_size / 1048576
		)
	end

	return {
		{ 'File',      file },
		{ 'Category',  ( tostring( item.category or '' ):gsub( '^%l', string.upper )) },
		{ 'Purity',    PURITY[ item.purity ] or '' },
		{ 'Views',     item.views     or '' },
		{ 'Favorites', item.favorites or '' },
		{ 'Date',      tostring( item.created_at or '' ):sub( 1, 10 ) }
	}
end



--- Search wallpapers with the current filters.
-- The API has a fixed page size, so the skin keeps only the first ones.
--
-- @return (table|nil) List of `{ url, image, full, label, info }`, `nil` on
--   failure
-- @return (string) Failure reason, when the first value is `nil`
--
-- @usage local list, reason = wallhaven.search()
function M.search()
	-- Request sync method
	local response = fetch( url.href )

	-- `url.href` is never logged, it holds the API key
	if not response.ok then
		return nil, ('status %d %s'):format( response.status, response.error )
	end


	local result = response:json()

	if not result or type( result.data ) ~= 'table' then
		return nil, 'unexpected answer'
	end


	local list = {}

	for _, item in ipairs( result.data ) do
		list[ #list + 1 ] = {
			url   = item.url,
			image = item.thumbs.large,
			full  = item.path, -- original size, for the download
			label = ( item.resolution:gsub( 'x', '×' )),
			info  = details( item )
		}
	end

	return list
end




local SORTING_LIST  = { 'relevance', 'random', 'date_added', 'views', 'favorites', 'toplist', 'hot' }
local ORDER_LIST    = { 'asc', 'desc' }
local TOPRANGE_LIST = { '1d', '3d', '1w', '1M', '3M', '6M', '1y' }


local function isBitOn( param, i )
	return url.query[ param ]:sub( i, i ) == '1'
end


local function toggleBit( param, i )
	local current = url.query[ param ]
	local newChar = current:sub( i, i ) == '1' and '0' or '1'

	url.query[ param ] = current:sub( 1, i - 1 ) .. newChar .. current:sub( i + 1 )
	dp:set( param, url.query[ param ] )
end


local function isSelected( param, list, i )
	return url.query[ param ] == list[ i ]
end


local function select( param, list, i )
	if isSelected( param, list, i ) then
		url.query[ param ] = ''
		dp:remove( param )
	else
		url.query[ param ] = list[ i ]
		dp:set( param, url.query[ param ] )
	end
end



--- Build the menu with the filters of this provider.
-- A new menu is needed each time, as it is destroyed after being shown.
--
-- @return (table) Menu of `menu.popupmenu`
--
-- @usage menu( rain.hwnd ):sub( wallhaven.menu(), 'Filters' ):show()
function M.menu()
	local menuPurity = menu()
		:add( 'SFW\t\t'     .. ( isBitOn( 'purity', 1 ) and '☑' or '☐' ), function() toggleBit( 'purity', 1 ) end )
		:add( 'Sketchy\t\t' .. ( isBitOn( 'purity', 2 ) and '☑' or '☐' ), function() toggleBit( 'purity', 2 ) end )
		:add( 'NSFW\t\t'    .. ( isBitOn( 'purity', 3 ) and '☑' or '☐' ), function() toggleBit( 'purity', 3 ) end )

	local menuCategory = menu()
		:add( 'General\t\t' .. ( isBitOn( 'categories', 1 ) and '☑' or '☐' ), function() toggleBit( 'categories', 1 ) end )
		:add( 'Anime\t\t'   .. ( isBitOn( 'categories', 2 ) and '☑' or '☐' ), function() toggleBit( 'categories', 2 ) end )
		:add( 'People\t\t'  .. ( isBitOn( 'categories', 3 ) and '☑' or '☐' ), function() toggleBit( 'categories', 3 ) end )

	local menuSorting = menu()
		:add( 'Relevance\t\t'  .. ( isSelected( 'sorting', SORTING_LIST, 1 ) and '◉' or '○' ), function() select( 'sorting', SORTING_LIST, 1 ) end )
		:add( 'Random\t\t'     .. ( isSelected( 'sorting', SORTING_LIST, 2 ) and '◉' or '○' ), function() select( 'sorting', SORTING_LIST, 2 ) end )
		:add( 'Date Added\t\t' .. ( isSelected( 'sorting', SORTING_LIST, 3 ) and '◉' or '○' ), function() select( 'sorting', SORTING_LIST, 3 ) end )
		:add( 'Views\t\t'      .. ( isSelected( 'sorting', SORTING_LIST, 4 ) and '◉' or '○' ), function() select( 'sorting', SORTING_LIST, 4 ) end )
		:add( 'Favorites\t\t'  .. ( isSelected( 'sorting', SORTING_LIST, 5 ) and '◉' or '○' ), function() select( 'sorting', SORTING_LIST, 5 ) end )
		:add( 'Toplist\t\t'    .. ( isSelected( 'sorting', SORTING_LIST, 6 ) and '◉' or '○' ), function() select( 'sorting', SORTING_LIST, 6 ) end )
		:add( 'Hot\t\t'        .. ( isSelected( 'sorting', SORTING_LIST, 7 ) and '◉' or '○' ), function() select( 'sorting', SORTING_LIST, 7 ) end )

	local menuOrder = menu()
		:add( 'Ascending\t\t'  .. ( isSelected( 'order', ORDER_LIST, 1 ) and '◉' or '○' ), function() select( 'order', ORDER_LIST, 1 ) end )
		:add( 'Descending\t\t' .. ( isSelected( 'order', ORDER_LIST, 2 ) and '◉' or '○' ), function() select( 'order', ORDER_LIST, 2 ) end )

	local menuTopRange = menu()
		:add( '1d\t\t' .. ( isSelected( 'topRange', TOPRANGE_LIST, 1 ) and '◉' or '○' ), function() select( 'topRange', TOPRANGE_LIST, 1 ) end )
		:add( '3d\t\t' .. ( isSelected( 'topRange', TOPRANGE_LIST, 2 ) and '◉' or '○' ), function() select( 'topRange', TOPRANGE_LIST, 2 ) end )
		:add( '1w\t\t' .. ( isSelected( 'topRange', TOPRANGE_LIST, 3 ) and '◉' or '○' ), function() select( 'topRange', TOPRANGE_LIST, 3 ) end )
		:add( '1M\t\t' .. ( isSelected( 'topRange', TOPRANGE_LIST, 4 ) and '◉' or '○' ), function() select( 'topRange', TOPRANGE_LIST, 4 ) end )
		:add( '3M\t\t' .. ( isSelected( 'topRange', TOPRANGE_LIST, 5 ) and '◉' or '○' ), function() select( 'topRange', TOPRANGE_LIST, 5 ) end )
		:add( '6M\t\t' .. ( isSelected( 'topRange', TOPRANGE_LIST, 6 ) and '◉' or '○' ), function() select( 'topRange', TOPRANGE_LIST, 6 ) end )
		:add( '1y\t\t' .. ( isSelected( 'topRange', TOPRANGE_LIST, 7 ) and '◉' or '○' ), function() select( 'topRange', TOPRANGE_LIST, 7 ) end )


	return menu()
		:sub( menuPurity,   'Purity'    )
		:sub( menuCategory, 'Category'  )
		:sub( menuSorting,  'Sorting'   )
		:sub( menuOrder,    'Order'     )
		:sub( menuTopRange, 'Top Range' )
end


return M
