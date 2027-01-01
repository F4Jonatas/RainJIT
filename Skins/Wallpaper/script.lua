--- Wallpaper slideshow.
-- The wallpapers come from a provider of the `providers` folder, chosen in the
-- menu. This script holds what is common to all of them: animation, download,
-- failure lock and the main menu.
--
-- A provider is a module with:
--
--  `name`    key of the provider in the depot
--  `title`   text of the header and of the menu
--  `search( limit )` returns a list of `{ url, image, label }`, or `nil` and
--   the failure reason. For the tooltip an item may also have `title`, `info`
--   (rows of `{ name, value }`) and `full` (address of the original size)
--  `menu()`  returns the menu with its filters
--
-- @script script
-- @author F4Jonatas
-- @license GPL v2.0 License


local depot   = require( 'depot' )
local meter   = require( 'meter' )
local anima   = require( 'meter.animate' )
local easings = require( 'tween.easing' )
local timer   = require( 'timer' )
local glass   = require( 'glass' )
local fetch   = require( 'fetch.utils' )
local lfs     = require( 'lfs' )
local tooltip = require( 'tooltip' )
local menu    = require( 'menu.popupmenu' )


local HEIGHT = rain:var( 'HEIGHT' )
local WIDTH  = rain:var( 'WIDTH'  )

local MAX_PIC    = 20
local RELOAD     = 600 -- seconds between two searches
local dp         = depot()
local thumbs     = {}
local pending    = {} -- wallpapers waiting for their downloads
local fetching   = 'stopped'
local actualPic  = 1
local nextPic    = 0
local totalPic   = 0
local aDuration  = dp:get( 'animation-duration', 1500 )
local aFunc      = dp:get( 'animation-function', 'OutExpo' )
local aDelay     = dp:get( 'animation-delay-ms', 35000 ) -- between transitions
local effect     = dp:get( 'animation-effect', 'zoomfade' ):lower()
local lastSearch = os.time()
local failure          -- why the skin is locked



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

	zoomout = {
		{ -- front
			from = { opacity = 255, scale = 1 },
			to   = { opacity = 0  , scale = 0.5 }
		},
		{ -- cover
			from = { opacity = 150, scale = 0.5 },
			to   = { opacity = 255, scale = 1 }
		}
	},

	slideright = {
		{ -- front
			from = { translateX = 0 },
			to   = { translateX = WIDTH }
		},
		{ -- cover
			from = { translateX = -WIDTH },
			to   = { translateX = 0 }
		}
	},

	slidedown = {
		{ -- front
			from = { translateY = 0 },
			to   = { translateY = HEIGHT }
		},
		{ -- cover
			from = { translateY = -HEIGHT },
			to   = { translateY = 0 }
		}
	},

	uncover = {
		{ -- front
			from = { translateX = 0 },
			to   = { translateX = -WIDTH }
		},
		{ -- cover
			from = {},
			to   = {}
		}
	},

	flip = {
		{ -- front
			from   = { scaleX = 1 },
			['50'] = { scaleX = 0 },
			to     = { scaleX = 0 }
		},
		{ -- cover
			from   = { scaleX = 0 },
			['50'] = { scaleX = 0 },
			to     = { scaleX = 1 }
		}
	},

	spin = {
		{ -- front
			from = { opacity = 255, scale = 1, angle = 0 },
			to   = { opacity = 0  , scale = 0, angle = 360 }
		},
		{ -- cover
			from = {},
			to   = {}
		}
	},

	diptoblack = {
		{ -- front, black at the middle and then gone
			from   = { opacity = 255, brightness = 255 },
			['50'] = { opacity = 255, brightness = 0 },
			['51'] = { opacity = 0 },
			to     = { opacity = 0  , brightness = 0 }
		},
		{ -- cover
			from   = { opacity = 0  , brightness = 0 },
			['49'] = { opacity = 0 },
			['50'] = { opacity = 255, brightness = 0 },
			to     = { opacity = 255, brightness = 255 }
		}
	},


	resolution = {
		from   = { fontalpha = 255, translateX = 0 },
		['50'] = { fontalpha = 0,   translateX = 10 },
		to     = { fontalpha = 255, translateX = 0 }
	}
}



-- The effects of the pictures, in the order of the menu. `easing` replaces the
-- one of the depot, which would leave the frame empty for most of the time.
-- `random` has no keyframes and stays last
local effects = {
	{ name = 'zoomfade',   title = 'Zoom Fade In'                       },
	{ name = 'zoomout',    title = 'Zoom Fade Out'                      },
	{ name = 'slideleft',  title = 'Slide Left'                         },
	{ name = 'slideright', title = 'Slide Right'                        },
	{ name = 'slideup',    title = 'Slide Up'                           },
	{ name = 'slidedown',  title = 'Slide Down'                         },
	{ name = 'uncover',    title = 'Uncover Left'                       },
	{ name = 'flip',       title = 'Flip',         easing = 'inOutQuad' },
	{ name = 'spin',       title = 'Spin'                               },
	{ name = 'diptoblack', title = 'Dip to Black', easing = 'inOutQuad' },
	{ name = 'random',     title = 'Random'                             }
}

-- The first and the last keyframe of a picture set all the properties, so
-- nothing of an effect is left on the meters when another one is used
local neutral = {
	opacity = 255, brightness = 255, angle = 0,
	scale = 1, scaleX = 1, translateX = 0, translateY = 0
}

for _, item in ipairs( effects ) do
	for _, side in ipairs( animaEffect[ item.name ] or {} ) do
		for _, frame in ipairs({ side.from, side.to }) do
			for property, value in pairs( neutral ) do
				frame[ property ] = frame[ property ] or value
			end
		end
	end
end

if effect ~= 'random' and not animaEffect[ effect ] then
	effect = 'zoomfade'
end



-- Forward declarations
local upgrade, refreshCard


--- Lock the skin after an unrecoverable failure.
-- The slideshow stops until the skin is refreshed, and the menu only offers the
-- provider switch and the restart.
-- @param (string) message - Reason, written to the log and shown in the tooltip
local function halt( message )
	fetching = 'failed'
	failure  = message
	print.error( '[wallpaper] ' .. Provider.name .. ': ' .. message )
	refreshCard()
end



-- Apply a acrylic effect
if dp:get( 'glass', true ) then
	glass( rain.hwnd, { effect  = 'acrylic', corners = 'round' })
end



local front = meter( 'image-front' )
local cover = meter( 'image-cover' )
local restn = meter( 'resolution' )

-- The label fades out, changes at the middle and fades back in
restn.anima = anima( restn, aDuration, aFunc )
	:keyframes( animaEffect.resolution )
	:on( '50', function()
		restn:text( thumbs[ nextPic ].label ):update()
	end )

--- Make a picture take the properties of the effects. All of them go into a
-- single transformation matrix, written when the meter is updated.
-- @param (table) picture - Image meter
local function transformable( picture )
	local update = picture.update
	local values = { scale = 1, scalex = 1, angle = 0, translatex = 0, translatey = 0 }

	for property in pairs( values ) do
		picture[ property ] = function( _, value )
			values[ property ] = tonumber( value )
		end
	end

	function picture:brightness( value )
		local level = math.floor( tonumber( value ) + 0.5 )
		self:option( 'imageTint', ('%d,%d,%d'):format( level, level, level ))
	end

	function picture:update( force )
		local function read( property )
			return tonumber( rain:var( '[&' .. self.name .. ':' .. property .. ']' )) or 0
		end

		-- window coordinates, also for a meter inside a container
		local x = read( 'X' ) + read( 'W' ) / 2
		local y = read( 'Y' ) + read( 'H' ) / 2

		-- scaled and turned around the center, then moved
		local angle  = math.rad( values.angle )
		local width  = math.max( values.scale * values.scalex, 0.001 )
		local height = math.max( values.scale, 0.001 )
		local a, b   = math.cos( angle ) * width, math.sin( angle ) * width
		local c, d   = -math.sin( angle ) * height, math.cos( angle ) * height

		self:option( 'transformationMatrix', ('%.7f;%.7f;%.7f;%.7f;%.7f;%.7f'):format(
			a, b, c, d,
			x - a * x - c * y + values.translatex,
			y - b * x - d * y + values.translatey
		))

		return update( self, force )
	end
end


transformable( front )
transformable( cover )

front.anima = anima( front, aDuration, aFunc )
cover.anima = anima( cover, aDuration, aFunc )

local lastRandom


--- Effect of the next transition: the chosen one, or any other for `random`,
-- without repeating the last one.
local function nextEffect()
	if effect ~= 'random' then
		return effect
	end

	local index

	repeat
		index = math.random( #effects - 1 )
	until effects[ index ].name ~= lastRandom

	lastRandom = effects[ index ].name
	return lastRandom
end


--- Give the pictures the keyframes and the easing of the next transition.
local function applyEffect()
	local name  = nextEffect()
	local curve = aFunc

	for _, item in ipairs( effects ) do
		if item.name == name then
			curve = item.easing or aFunc
		end
	end

	for index, picture in ipairs({ front, cover }) do
		picture.anima:keyframes( animaEffect[ name ][ index ] )
		picture.anima.easing = easings[ curve:lower() ]
	end
end


applyEffect()



-- Time between two transitions
local wait = timer.after( aDelay, function()
	restn.anima:play()
	front.anima:play()
	cover.anima:play()
end )



--- Put the current and the next picture on the meters, ready to animate.
-- @param (boolean) [force] - Reload the files, when their names did not change.
local function showCurrent( force )
	nextPic = actualPic % totalPic + 1

	front:image(('thumb%02d'):format( actualPic )):update( force )
	cover:image(('thumb%02d'):format( nextPic )):update( force )

	applyEffect()
	front.anima:cancel() -- back to the first keyframe
	cover.anima:cancel()
	rain:bang( 'redraw' )
end



-- End of the transition
front.anima:onfinish( function()
	actualPic = actualPic % totalPic + 1
	showCurrent()
	refreshCard()

	if os.time() - lastSearch >= RELOAD then
		lastSearch = os.time()
		upgrade() -- the end of the download restarts the wait
	else
		wait:restart()
	end
end )



local TIP = {
	font            = 'Segoe UI',
	fontSize        = 10,
	titleFontSize   = 11,
	backdrop        = 'acrylic',
	backdropCorner  = 'round',
	backgroundColor = 0x00000080,
	dark            = true,
	margin          = 12,
	maxWidth        = 360,
	fadeDuration    = 150,
	delay           = 400,
	styles          = { dim = '160,160,160' }
}

local card         -- tooltip of the picture, with the links
local shown        -- wallpaper the card describes, the links act on it
local overPicture  -- whether the mouse is on the picture
local notice       -- short answer of a link
local header       -- tooltip of the icon and of the title
local headerOwner  -- meter of the header tooltip



local function options( extra )
	local result = {}

	for key, value in pairs( TIP ) do result[ key ] = value end
	for key, value in pairs( extra or {} ) do result[ key ] = value end

	return result
end



local function notify( text )
	if notice then
		notice:destroy()
	end

	notice = tooltip( text, options({ delay = 0, timeout = 2000 }))
end



--- Save the original size of a wallpaper. The folder is asked the first time.
-- @param (table) item - Wallpaper with `full`
local function download( item )
	local folder = dp:get( 'download-folder' )

	if not folder then
		folder = lfs.selectFolder( 'Please select a folder for the wallpapers.' )

		if not folder then return end

		dp:set( 'download-folder', folder )
	end

	local name = ( item.full:match( '[^/]+$' ):gsub( '[^%w%._%-]', '_' ))

	notify( 'Downloading…' )

	fetch.async( item.full, { onlyASCII = true }):send( function( _, response )
		local kind = response.ok and response:headers()[ 'content-type' ] or ''
		local ok, message = false, ('status %d %s'):format( response.status, response.error )

		if kind:find( '^image/' ) then
			ok, message = response:save( folder .. '\\' .. name )
		end

		if ok then
			notify( 'Saved' )
		else
			print.warn(('[wallpaper] could not download: %s %s'):format( item.full, message ))
			notify( 'Download failed' )
		end
	end )
end



--- A link of the card was clicked.
local function follow( link )
	if not shown then return end

	if link == 'download' then
		download( shown )

	elseif link == 'copy' then
		rain:bang( 'setClip', shown.url )
		notify( 'Link copied' )

	elseif link == 'open' then
		rain:bang( shown.url )
	end
end



--- Text and title of the card.
local function describe()
	if fetching == 'failed' then
		shown = nil
		return tooltip.escape( failure ) .. '\n\nRight-click the skin to restart.', 'Search failed'
	end

	shown = thumbs[ actualPic ]

	if not shown then
		return 'Searching…', Provider.title
	end

	local lines = {}

	for _, row in ipairs( shown.info or {} ) do
		if row[2] ~= '' then
			lines[ #lines + 1 ] = ('[%s]{dim}  %s'):format( row[1], tooltip.escape( tostring( row[2] )))
		end
	end

	lines[ #lines + 1 ] = ('[Slideshow]{dim}  %d of %d'):format( actualPic, totalPic )
	lines[ #lines + 1 ] = ''
	lines[ #lines + 1 ] = ( shown.full and '[Download](download)  ·  ' or '' )
		.. '[Copy link](copy)  ·  [Open page](open)'

	return table.concat( lines, '\n' ), tooltip.escape( shown.title or shown.label )
end



--- Write the card again when the picture changes. Not while the mouse is on it,
-- so its links keep acting on what it shows.
refreshCard = function()
	if overPicture and card and card:isVisible() and not card:isHovered() then
		local text, title = describe()
		card:update( text, { title = title })
	end
end



local picture = meter( 'container' )

picture:event( 'over', function()
	overPicture = true

	local text, title = describe()

	-- still on screen, as the mouse came back from it
	if card and card:isVisible() then
		card:update( text, { title = title })
		return
	end

	-- a new one appears next to the mouse
	if card then
		card:destroy()
	end

	card = tooltip( text, options({ title = title, interactive = true, onlink = follow }))
end )

-- the card waits a moment, so the mouse can go to it
picture:event( 'leave', function()
	overPicture = false

	if card then
		card:hide()
	end
end )

picture:update()



local function hideHeader()
	if header then
		header:destroy( TIP.fadeDuration )
		header, headerOwner = nil, nil
	end
end



for _, name in ipairs({ 'icon', 'title' }) do
	local target = meter( name )

	target:event( 'over', function()
		hideHeader()

		local current = ''

		for _, item in ipairs( effects ) do
			if item.name == effect then current = item.title end
		end

		headerOwner = name
		header = tooltip(
			('[Provider]{dim}  %s\n[Effect]{dim}  %s\nRight-click for the menu'):format( Provider.title, current ),
			options()
		)
	end )

	-- the next meter may be entered before this one is left
	target:event( 'leave', function()
		if headerOwner == name then
			hideHeader()
		end
	end )

	target:update()
end



function rain:init()
	meter( 'title' ):text( Provider.title ):update()
	rain:bang( 'redraw' )
	upgrade()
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
		wait:restart()
		return
	end


	thumbs    = saved
	totalPic  = #saved
	actualPic = 1

	-- forced, as the file names are the same of the previous set
	showCurrent( true )

	fetching = 'done'

	restn:text( thumbs[1].label ):update()
	rain:bang( 'redraw' )
	refreshCard()
	wait:restart()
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



local function restart()
	rain:bang( 'refresh' )
end


--- Change the effect of the pictures. A transition already running ends as it
-- started.
-- @param (string) name - Key of `animaEffect`
local function setEffect( name )
	effect = name
	dp:set( 'animation-effect', name )

	-- while running, the end of the transition takes the new one
	if front.anima.playState ~= 'running' then
		applyEffect()
		front.anima:cancel() -- to the first keyframe of the new effect
		cover.anima:cancel()
		rain:bang( 'redraw' )
	end
end


function openMenu()
	local menuProvider = menu()

	for _, item in ipairs( providers ) do
		menuProvider:add( item.title .. '\t\t' .. ( item == Provider and '◉' or '○' ), function()
			dp:set( 'provider', item.name )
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


	local menuAnimation = menu()

	for _, item in ipairs( effects ) do
		menuAnimation:add( item.title .. '\t\t' .. ( item.name == effect and '◉' or '○' ), function()
			setEffect( item.name )
		end)
	end


	menu( rain.hwnd )
		:add( 'Copy Wallpaper URL', function()
			if not thumbs[ actualPic ] then return end
			rain:bang( 'setClip', thumbs[ actualPic ].url )
		end)

		:add( '---' )
		:add( 'Settings' )
		:sub( menuProvider,    'Provider'  )
		:sub( Provider.menu(), 'Filters'   )
		:sub( menuAnimation,   'Animation' )

		:add( '---' )
		:add( 'Restart Skin', restart )
		:add( 'Default Menu', function() rain:bang( 'skinMenu' ) end )
		:show()
end
