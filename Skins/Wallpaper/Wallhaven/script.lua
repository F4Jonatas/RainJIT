

local depot  = require( 'depot' )
local meter  = require( 'meter' )
local anima  = require( 'meter.animate' )
local glass  = require( 'glass' )
local fetch  = require( 'fetch.utils' )
local msgbox = require( 'winapi.msgbox' )
local menu   = require( 'menu.popupmenu' )


local HEIGHT = rain:var( 'HEIGHT' )
local WIDTH  = rain:var( 'WIDTH'  )

local MAX_PIC    = 20
local dp         = depot()
local thumbs     = {}
local pending    = {} -- search results waiting for their downloads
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



-- Forward declarations
local fetchState
local upgrade


--- Lock the whole skin after an unrecoverable failure.
-- The slideshow and the mouse actions stop until the skin is refreshed.
-- @param (string) message - Reason, written to the Rainmeter log
local function halt( message )
	fetching = 'failed'
	print.error( '[wallhaven] ' .. message )
end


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
		actualPic  = actualPic == totalPic and 1 or actualPic + 1
		nextPic    = nextPic   == totalPic and 1 or actualPic + 1
		tik        = 0

		-- change pictures for next step
		front:image(('thumb%02d'):format( actualPic )):update()
		cover:image(('thumb%02d'):format( nextPic )):update()

		front.anima:restart()
		cover.anima:restart()
		restn.anima:reverse()



		-- update thumbs
		if upgradable then
			if fetching ~= 'done' then return end

			upgradable = false
			upgrade()
		end


		-- The animation for meter[resolution] finishes first, and I change the fade.
		-- Then, the animation for meter[image-front] will finish, and the other 'if' will reverse the fade again.
		elseif restn.anima.playState == 'finished' then
			restn:text( thumbs[ nextPic ].resolution:gsub( 'x', '×' ) ):update()
			restn.anima:reverse()
	end


	-- update database
	if math.fmod( au, reload ) == 0 then
		upgradable = true
	end
end





--- Crete one callback for all requests.
-- Only the downloaded thumbnails are kept, so `thumbNN.png` always matches
-- `thumbs[ NN ]`.
-- @param (table) list - All responses, in the same order as `pending`
local promise = fetch.promiseAll( function( list )
	local downloads = {}

	for index, response in ipairs( list ) do
		if response.ok and response:text() ~= '' then
			downloads[ #downloads + 1 ] = { response = response, data = pending[ index ] }

		else
			print.warn(('[wallhaven] download failed: %s (status %d) %s'):format(
				pending[ index ].thumbs.large, response.status, response.error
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
				print.warn(('[wallhaven] could not save: %s %s'):format( item.data.thumbs.large, message ))
			end
		end
	end


	if #saved < 2 then
		-- There is no previous set, or a partial save already overwrote it
		if #thumbs == 0 or #saved > 0 then
			return halt( 'not enough thumbnails for the slideshow' )
		end

		print.warn( '[wallhaven] keeping the previous thumbnails' )
		fetching = 'done'
		return
	end


	thumbs    = saved
	totalPic  = #saved
	actualPic = 1
	nextPic   = 2
	tik       = 0

	front:image( 'thumb01' ):update()
	cover:image( 'thumb02' ):update()

	front.anima:restart()
	cover.anima:restart()

	fetching = 'done'

	dp:set( 'wall-url', thumbs[1].url )
	restn:text( thumbs[1].resolution:gsub( 'x', '×' ) ):update()
end )




upgrade = function()
	fetching = 'working'

	-- Request sync method
	local response = fetch( url.href )

	-- `url.href` is never logged, it holds the API key
	if not response.ok then
		return halt(('search failed (status %d) %s'):format( response.status, response.error ))
	end


	local result = response:json()

	if not result or type( result.data ) ~= 'table' or #result.data == 0 then
		return halt( 'search returned no wallpapers' )
	end


	pending = {}

	for index, value in ipairs( result.data ) do
		if index > MAX_PIC then break end

		pending[ index ] = value
		promise( value.thumbs.large )
	end
end



function doubleClick()
	if fetching == 'failed' then return end

	local response = msgbox( 'Do you want to open the image link?' )
	if response == 6 then
		rain:bang(
			#thumbs > 0
			and thumbs[ actualPic ].url
			or  dp:get( 'wall-url', 'https://wallhaven.cc' )
		)
	end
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




function openMenu()
	if fetching == 'failed' then return end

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


	menu( rain.hwnd )
		:add( 'Copy Wallpaper URL', function()
			if not thumbs[ actualPic ] then return end
			rain:bang( '!setClip', thumbs[ actualPic ].url )
		end)

		:add( '---' )
		:add( 'Settings' )

		:sub(
			menu()
				:sub( menuPurity,   'Purity'    )
				:sub( menuCategory, 'Category'  )
				:sub( menuSorting,  'Sorting'   )
				:sub( menuOrder,    'Order'     )
				:sub( menuTopRange, 'Top Range' )
		, 'Filters' )

		:add( '---' )
		:add( 'Restart Skin', function() rain:bang( '!refresh'  ) end )
		:add( 'Default Menu', function() rain:bang( '!skinMenu' ) end )
		:show()
end
