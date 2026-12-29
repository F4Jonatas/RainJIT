--- Streams online radio stations via Windows Media Player (WMPlayer.OCX).
-- Polls a "now playing" API once per second to display the current track
-- and artist. The player COM object is created on demand and released
-- (GC'd) on pause or stop, so it only exists while actually streaming.
--
-- The skin may update hundreds of times per second (for animations), so
-- `rain:update` only forwards to `loadTitle` once every `TICK_INTERVAL`
-- milliseconds, measured by accumulating `dt`.
--
-- The real `player.playState` is the only source of truth for what the
-- player is doing. The user's *intent* (play or pause) lives in
-- `desiredState` and is persisted in the depot; `syncState` reconciles the
-- two on every `loadTitle` run, so the skin recovers by itself when the
-- stream dies silently (suspend, hibernate, shutdown/boot, network loss...).
--
-- @author F4Jonatas
-- @license GPL v2.0 License

local depot  = require( 'depot' )
local meter  = require( 'meter' )
local hotkey = require( 'hotkey' )
local glass  = require( 'glass' )
local fetch  = require( 'fetch' )
local lfs    = require( 'lfs' )
local paleta = require( 'paleta' )
local luacom = import( 'luacom' )

--- Draws one frame of the visualizer; only in the waves skin.
-- @local (function|boolean) drawWaves
local drawWaves = rain.args.skin == 'waves' and require( rain:var( 'Style' ) == 'Charts' and 'charts' or 'waves' )

local dp = depot()

--- Index (1-based) of the currently selected station in `radio`.
-- Persisted across sessions via the depot.
-- @local (number) iRadio
local iRadio = dp:get( 'radio-index', 1 )

--- List of available station IDs, as understood by the radio.de / radio-api.net API.
-- @local (table) radio
local radio = { 'energy98', 'jbfm', 'hunterpop' }

--- Name of the currently selected station.
-- @local (string) radioTitle
local radioTitle

--- Meter name constants.
-- Centralised so meter creation and `self.name` comparisons can never drift apart.
-- @local (string) METER_PLAY
-- @local (string) METER_NEXT
-- @local (string) METER_PREV
local METER_PLAY = 'controls-play_plause'
local METER_NEXT = 'controls-next'
local METER_PREV = 'controls-prev'

--- Interval, in milliseconds, between two `loadTitle` runs.
-- @local (number) TICK_INTERVAL
local TICK_INTERVAL = 1000

--- Maximum gap, in seconds, between two `loadTitle` runs before the skin
-- assumes the machine was suspended/hibernated. The old stream is dead
-- after that even if WMPlayer still reports it as playing.
-- @local (number) SUSPEND_GAP
local SUSPEND_GAP = 10

--- Number of consecutive `loadTitle` runs the player may stay in a
-- non-Playing state (buffering, reconnecting, stopped, ended...) while
-- playback is wanted, before the stream is considered lost. Also covers
-- the initial connection right after the skin loads (e.g. at boot, before
-- the network is up).
-- @local (number) STALL_TICKS
local STALL_TICKS = 15

--- Seconds after which an unanswered now-playing request is considered
-- lost, so a dropped connection can't block new requests forever.
-- @local (number) FETCH_TIMEOUT
local FETCH_TIMEOUT = 10

--- Opacity (0-255) of the station color over the acrylic glass.
-- @local (number) GLASS_OPACITY
local GLASS_OPACITY = 160

--- Display text for each WMPlayer `playState` that isn't Playing (3).
-- Playing is handled separately in `loadTitle`, since it shows the live
-- now-playing title/artist instead of a fixed label.
-- @see https://learn.microsoft.com/en-us/previous-versions/windows/desktop/wmp/player-playstate
-- @local (table) PLAYSTATE_TEXT
local PLAYSTATE_TEXT = {
	[0]  = 'Undefined',
	[1]  = 'Stopped',
	[2]  = 'Paused',
	[4]  = 'Seeking',
	[5]  = 'Seeking',
	[6]  = 'Buffering',
	[7]  = 'Connecting',
	[8]  = 'Stream ended',
	[9]  = 'Loading',
	[10] = 'Ready',
	[11] = 'Reconnecting',
}

local body = meter( 'body' )
local song = meter( 'song' )
local play = meter( METER_PLAY, 2 )
local next = meter( METER_NEXT, 2 )
local prev = meter( METER_PREV, 2 )

-- Forward declarations
local player
local loadRadio
local loadTitle

--- What the person wants: 3 = playing, 2 = paused (WMPlayer `playState` values).
-- Restored from the depot; updated only by `setPlayIcon`.
-- @local (number) desiredState
local desiredState = dp:get( 'radio-state', 3 )

--- Last state drawn on the play/pause button, to skip redundant redraws.
-- @local (number) shownState
local shownState

--- Last text drawn on the `song` meter, to skip redundant redraws.
-- @local (string) shownText
local shownText

--- Label shown in the `song` meter while no player exists.
-- @local (string) idleLabel
local idleLabel = PLAYSTATE_TEXT[ 2 ]

--- Consecutive `loadTitle` runs spent in a non-Playing state while `desiredState` is 3.
-- @local (number) stallTicks
local stallTicks = 0

--- `os.time()` of the last `loadTitle` run, used to detect suspend/resume.
-- @local (number) lastTick
local lastTick = os.time()

--- Milliseconds accumulated from `dt` since the last `loadTitle` run.
-- Starts full so the first update runs `loadTitle` immediately.
-- @local (number) elapsed
local elapsed = TICK_INTERVAL

--- `os.time()` when the in-flight now-playing request started, or `nil`
-- when none is pending.
-- @local (number|nil) fetchStarted
local fetchStarted

luacom.config.abort_on_error     = false
luacom.config.abort_on_API_error = false



--- Applies the acrylic glass, tinted with a station color.
-- Does nothing when the glass is disabled in the depot.
-- @param (number) [color] - Tint as `0xRRGGBB`; no tint when `nil`.
local function applyGlass( color )
	if not dp:get( 'glass', true ) then return end

	glass( rain.hwnd, {
		effect      = 'acrylic',
		corners     = 'round',
		effect_opts = color and { color = color, opacity = GLASS_OPACITY }
	})
end



--- Returns the color of a station, cached in the depot. On the first time it
-- is extracted from the cover: a dark tone, so the white text stays readable.
-- Delete the `color-<station>` key to extract it again.
-- @param (string) station - Station ID.
-- @param (string) cover - Absolute path of the cover image.
-- @return (number|nil) Color as `0xRRGGBB`, or `nil` if the cover can't be read.
local function stationColor( station, cover )
	local key   = 'color-'.. station
	local color = dp:get( key )
	if color then return color end

	local image = paleta.load( cover )
	if not image then return nil end

	local dark = image:extract().Dark4
	paleta.close()

	color = bit.bor( bit.lshift( dark[1], 16 ), bit.lshift( dark[2], 8 ), dark[3] )
	dp:set( key, color )

	return color
end



-- The cached color is applied right away, before any request.
applyGlass( dp:get( 'color-'.. radio[ iRadio ] ))



--- Sets the text of the `song` meter, skipping redundant redraws.
-- @param (string) text - Text to display.
local function setSong( text )
	if text ~= shownText then
		shownText = text
		song:text( text ):update()
	end
end



--- Creates the WMPlayer COM object if it does not exist yet.
-- @return (table) The player object.
local function ensurePlayer()
	if not player then
		player = luacom.CreateObject( 'WMPlayer.OCX' )
		player.uiMode = 'invisible'
		player.settings.autoStart = true
	end

	return player
end



--- Stops and releases the WMPlayer COM object, freeing its resources.
-- Safe to call when the player is already gone or its COM object is dead.
local function releasePlayer()
	if player then
		pcall( function() player.controls:stop() end )
		player = nil
		collectgarbage()
	end
end



--- Sets the play/pause button icon, records the wanted state and persists
-- it, without touching the COM object. Redraws only when the state changes.
-- @param (number) state - 2 = paused (play glyph), 3 = playing (pause glyph).
local function setPlayIcon( state )
	desiredState = state

	if state == shownState then return end
	shownState = state

	if state == 3 then
		play:text( '[\\XEB33]' ):update()
	else
		play:text( '[\\XEDDA]' ):update()
	end

	dp:set( 'radio-state', state )
end



--- Starts playback: creates the player, points it at the current
-- station's stream and plays. Does nothing if a player already exists.
local function startPlayback()
	if player then return end

	setPlayIcon( 3 )
	stallTicks = 0

	ensurePlayer()
	loadRadio()
	player.controls:play()
end



--- Pauses playback and releases the player, so nothing stays alive
-- while the radio isn't in use.
-- @param (string) [label] - Text shown in the `song` meter while idle (defaults to "Paused").
local function pausePlayback( label )
	idleLabel  = label or PLAYSTATE_TEXT[ 2 ]
	stallTicks = 0

	setPlayIcon( 2 )
	releasePlayer()
end



--- Toggles playback between playing and paused and updates the UI.
-- Shared by the on-skin play/pause button and the media-key hotkey, so
-- the toggle logic exists in exactly one place.
local function togglePlayPause()
	if desiredState == 3 then
		pausePlayback()
	else
		startPlayback()
	end
end



--- Moves the station selection forward or backward (clamped to the list
-- bounds) and reloads the stream. Shared by the on-skin prev/next
-- buttons and the media-key hotkey.
-- @param (number) direction - +1 to advance to the next station, -1 for the previous.
local function changeStation( direction )
	if direction > 0 then
		iRadio = math.min( iRadio + 1, #radio )
	else
		iRadio = math.max( iRadio - 1, 1 )
	end

	loadRadio()
	dp:set( 'radio-index', iRadio )
end



--- Reconciles the skin and the script variables with what the player is
-- really doing. Called at the start of every `loadTitle` run.
--
-- While playback is wanted (`desiredState == 3`), it falls back to paused
-- and releases the player when:
--
-- * a suspend/hibernate resume is detected (gap between runs above `SUSPEND_GAP`);
-- * the player object is missing;
-- * the player stays out of the Playing state for `STALL_TICKS` runs.
--
-- @return (number|nil) The current `playState`, or `nil` when no player exists.
local function syncState()
	local now     = os.time()
	local resumed = now - lastTick > SUSPEND_GAP
	lastTick = now

	if desiredState ~= 3 then
		return nil
	end

	if resumed or not player then
		pausePlayback()
		return nil
	end

	local playState = player.playState or 0

	if playState == 3 then
		stallTicks = 0
	else
		stallTicks = stallTicks + 1

		if stallTicks >= STALL_TICKS then
			pausePlayback( 'Stream lost' )
			return nil
		end
	end

	return playState
end



--- Splits an `Artist - Title` text at the first hyphen surrounded by spaces,
-- so hyphens inside names (`Jay-Z`) or after the separator are kept.
-- @param (string) title - Now-playing text.
-- @return (string) Music name, or the whole text when there is no separator.
-- @return (string|nil) Artist name, or `nil` when there is no separator.
local function splitTitle( title )
	local artist, music = title:match( '^(.-)%s+%-%s+(.+)$' )
	if not artist then return title end

	return music, artist
end



--- Rainmeter lifecycle hook: runs on every update cycle, which may be
-- hundreds of times per second. Draws the audio lobes on every run, but
-- accumulates `dt` and only runs `loadTitle` once every `TICK_INTERVAL`
-- milliseconds.
--
-- The accumulator resets to zero (instead of subtracting the interval) so
-- a long stall, such as a suspend, does not trigger a burst of catch-up runs.
-- @param (number) au - Accumulated updates (unused).
-- @param (number) dt - Delta time, in seconds, since the last update.
function rain:update( au, dt )
	if drawWaves then
		drawWaves( player ~= nil and player.playState == 3, dt )
	end

	elapsed = elapsed + ( dt * 1000 )

	if elapsed < TICK_INTERVAL then return end
	elapsed = 0
	loadTitle()
end



--- Click handler shared by the play/pause, previous and next meters.
-- @param (table) self - The meter that was clicked.
-- @param (table) event - The click event.
local function click( self, event )
	if self.name == METER_PLAY then
		togglePlayPause()
	elseif self.name == METER_PREV then
		changeStation( -1 )
	elseif self.name == METER_NEXT then
		changeStation( 1 )
	end
end



--- Rainmeter lifecycle hook: runs once when the skin is (re)loaded.
-- Restores the station info (title, cover, next/prev affordance) without
-- creating the player. The player is only created here if the previous
-- session was playing (including after a shutdown/boot); `syncState` then
-- validates the real state on the following runs. Otherwise it stays
-- uncreated until the person presses play.
function rain:init()
	if desiredState == 3 then
		startPlayback()
	else
		setPlayIcon( 2 )
		loadRadio()
	end

	lastTick = os.time()
end



play:event( 'leftdown', click )
next:event( 'leftdown', click )
prev:event( 'leftdown', click )

--- Syncs the state and displays the matching text for the `song` meter.
-- Runs once every `TICK_INTERVAL` milliseconds (see `rain:update`).
--
-- Text is driven by the real WMPlayer `playState` (Playing, Buffering,
-- Reconnecting, etc.). Only Playing triggers the now-playing fetch;
-- every other state shows a fixed label. When no player exists (nothing
-- in use), the idle label and station name are shown without touching
-- the COM object.
--
-- A new request is not started while the previous one is still pending
-- (or until `FETCH_TIMEOUT` passes), and a response that arrives after
-- the station changed or playback stopped is discarded.
function loadTitle()
	local playState = syncState()

	if not playState then
		setSong( idleLabel ..'\n'.. ( radioTitle or '' ) )
		return
	end

	if playState ~= 3 then
		setSong( PLAYSTATE_TEXT[ playState ] or 'Unknown' )
		return
	end

	if fetchStarted and os.time() - fetchStarted < FETCH_TIMEOUT then
		return
	end

	local station = iRadio
	fetchStarted  = os.time()

	-- It needs to be an asynchronous method. Otherwise, the entire Rainmeter process will freeze for a moment.
	fetch.async( 'https://api.radio.de/stations/now-playing?stationIds='.. radio[ station ] )
		:send( function( self, response )
			fetchStarted = nil

			-- The player may have been released, or the station changed, while the request was in flight.
			if desiredState ~= 3 or not player or station ~= iRadio then return end

			if not response.ok then
				error( 'Failed to fetch radio.net data.\nError: ('.. response.status ..') '.. response.error )

			else
				local data = response:json()
				if not data then
					error( 'Failed to parse JSON data.\nError: '..  response.error )
				end

				if #data > 0 then
					local music, artist = splitTitle( data[1].title )
					setSong( music ..'\n'.. ( artist or radioTitle or '' ) )
				else
					setSong( 'Listening\n'.. ( radioTitle or '' ) )
				end
			end
		end )
end



--- Downloads (and caches) the station's cover art, tints the glass with its
-- color and applies the brand colours to the skin's background gradient.
-- The cover is only requested when it isn't already cached on disk.
-- @param (table) data - Station details payload from `loadRadio()`'s request.
local function downloadCover( data )
	local picture = '#CURRENTPATH#icons/'.. radio[ iRadio ] ..'.png'

	if not lfs.exists( rain:var( picture ) ) then
		fetch( data.logo100x100 ):save( picture )
	end

	meter( 'image' ):image( radio[ iRadio ] ):update()

	applyGlass( stationColor( radio[ iRadio ], rain:absPath( picture )))

	if rain.args.skin == 'defalt' then
		body:lgradient(( '240 | %s40 ; 0.0 | %s40 ; 1.0' ):format(
			data.strikingColor1:gsub( '^#', '' ),
			data.strikingColor2 == '' and 'ffffff' or data.strikingColor2:gsub( '^#', '' )
		)):update()
	end
end



--- Refreshes the station's own info: name, cover art/gradient and the
-- next/prev affordance for the list bounds. If a player already exists
-- (i.e. playback is in use), it is also pointed at the new stream URL
-- and its volume restored; `loadRadio` never creates the player itself.
function loadRadio()
	if iRadio == #radio then
		next:fontalpha( 100 ):update()
	else
		next:fontalpha( 255 ):update()
	end

	if iRadio == 1 then
		prev:fontalpha( 100 ):update()
	else
		prev:fontalpha( 255 ):update()
	end


	local request = fetch( 'https://prod.radio-api.net/stations/details?stationIds='.. radio[ iRadio ] )
	if not request.ok then
		error( 'Failed to fetch radio.net data.\nError: ('.. request.status ..') '.. request.error )

	else
		local data = request:json()
		if not data then
			error( 'Failed to parse JSON data.\nError: '.. request.error )
		else
			data = data[1]
		end

		radioTitle = data.name

		if player then
			player.url = data.streams[1].url
			player.settings.volume = dp:get( 'volume', 50 )
		end

		downloadCover( data )

		-- These requests are synchronous and can block for a while; that
		-- delay must not be mistaken for a suspend by `syncState`.
		lastTick = os.time()
	end
end



--- Registers global media-key hotkeys so playback can be controlled
-- even when the skin doesn't have focus.
hotkey.keyboard({
	on    = 'press',
	focus = true,
	vk    = {
		'VK_MEDIA_STOP',
		'VK_MEDIA_PLAY_PAUSE',
		'VK_VOLUME_UP',
		'VK_VOLUME_DOWN',
		'VK_MEDIA_NEXT_TRACK',
		'VK_MEDIA_PREV_TRACK'
	},

	-- @param (table) event - Key event with a `vk` field naming the virtual key pressed.
	callback = function( event )
		if event.vk == 'VK_MEDIA_STOP' then
			pausePlayback( PLAYSTATE_TEXT[ 1 ] )

		elseif event.vk == 'VK_MEDIA_PLAY_PAUSE' then
			togglePlayPause()

		elseif event.vk == 'VK_VOLUME_UP' or event.vk == 'VK_VOLUME_DOWN' then
			local volume = dp:get( 'volume', 100 )
			volume = event.vk == 'VK_VOLUME_DOWN'
				and math.max( volume - 1, 0 )
				or math.min( volume + 1, 100 )

			if player then
				player.settings.volume = volume
			end

			dp:set( 'volume', volume )

		elseif event.vk == 'VK_MEDIA_NEXT_TRACK' or event.vk == 'VK_MEDIA_PREV_TRACK' then
			changeStation( event.vk == 'VK_MEDIA_PREV_TRACK' and -1 or 1 )
		end

		return false
	end
})
