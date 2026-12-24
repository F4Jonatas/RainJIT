--- Wallpaper slideshow.
-- The wallpapers come from a provider of the `providers` folder, chosen in the
-- menu. This script holds what is common to all of them: animation, download,
-- failure lock and the main menu.
--
-- A provider is a module with:
--
--  `name`    key of the provider in the depot
--  `title`   text of the header and of the menu
--  `home`    address opened while there is no picture
--  `search( limit )` returns a list of `{ url, image, label }`, or `nil` and
--   the failure reason
--  `menu()`  returns the menu with its filters
--
-- @script script
-- @author F4Jonatas
-- @license GPL v2.0 License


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



-- The providers, in the order of the menu. The first one is the default
local providers = {
	require( 'providers.wallhaven' ),
	require( 'providers.uhdpaper'  )
}

local Provider = providers[1]

for _, item in ipairs( providers ) do
	if item.name == dp:get( 'provider' ) then
		Provider = item
	end
end

-- Data of the chosen provider
local store = depot( Provider.name )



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


--- Lock the skin after an unrecoverable failure.
-- The slideshow and the double click stop until the skin is refreshed, and the
-- menu only offers the provider switch and the restart.
-- @param (string) message - Reason, written to the Rainmeter log
local function halt( message )
	fetching = 'failed'
	print.error( '[wallpaper] ' .. Provider.name .. ': ' .. message )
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
	meter( 'title' ):text( Provider.title ):update()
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
			restn:text( thumbs[ nextPic ].label ):update()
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
			print.warn(('[wallpaper] download failed: %s (status %d) %s'):format(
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
				print.warn(('[wallpaper] could not save: %s %s'):format( item.data.image, message ))
			end
		end
	end


	if #saved < 2 then
		-- There is no previous set, or a partial save already overwrote it
		if #thumbs == 0 or #saved > 0 then
			return halt( 'not enough pictures for the slideshow' )
		end

		print.warn( '[wallpaper] keeping the previous pictures' )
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

	store:set( 'wall-url', thumbs[1].url )
	restn:text( thumbs[1].label ):update()
end )




upgrade = function()
	fetching = 'working'

	-- protected, so an unexpected answer also locks the skin
	local ok, list, reason = pcall( Provider.search, MAX_PIC )

	if not ok then
		return halt( 'search failed: ' .. tostring( list ))
	end

	if not list then
		return halt( 'search failed: ' .. tostring( reason ))
	end

	if #list == 0 then
		return halt( 'search returned no wallpapers' )
	end


	pending = {}

	for index, item in ipairs( list ) do
		if index > MAX_PIC then break end

		pending[ index ] = item

		-- some image addresses have spaces
		promise( item.image, { onlyASCII = true })
	end
end



function doubleClick()
	if fetching == 'failed' then return end

	-- read before the dialog, the slideshow goes on while it is open
	local address = thumbs[ actualPic ]
		and thumbs[ actualPic ].url
		or  store:get( 'wall-url', Provider.home )

	if msgbox( 'Do you want to open the image link?' ) == 6 then
		rain:bang( address )
	end
end




local function restart()
	rain:bang( '!refresh' )
end


function openMenu()
	local menuProvider = menu()

	for _, item in ipairs( providers ) do
		menuProvider:add( item.title .. '\t\t' .. ( item == Provider and '◉' or '○' ), function()
			dp:set( 'provider', item.name )
			restart()
		end)
	end


	-- locked: only the way out
	if fetching == 'failed' then
		menu( rain.hwnd )
			:sub( menuProvider, 'Provider' )
			:add( '---' )
			:add( 'Restart Skin', restart )
			:show()

		return
	end


	menu( rain.hwnd )
		:add( 'Copy Wallpaper URL', function()
			if not thumbs[ actualPic ] then return end
			rain:bang( '!setClip', thumbs[ actualPic ].url )
		end)

		:add( '---' )
		:add( 'Settings' )
		:sub( menuProvider,    'Provider' )
		:sub( Provider.menu(), 'Filters'  )

		:add( '---' )
		:add( 'Restart Skin', restart )
		:add( 'Default Menu', function() rain:bang( '!skinMenu' ) end )
		:show()
end
