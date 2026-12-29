--- Animate meter extension.
-- Keyframe animations inspired by `Element.animate()` of the Web Animations API.
-- The values are applied to a meter and the frames are driven by the native
-- `timer` module, so the skin does not need an `Update` function for them.
--
-- An animation starts only with `:play()`. While at least one is running the
-- module sends one `!Redraw` per frame, after all of them were applied.
-- Durations and delays are in milliseconds.
--
-- @usage
-- local animate = require( 'meter.animate' )
--
-- local fade = animate( label, 1500, 'outQuad' )
--   :keyframes({
--     from   = { fontalpha = 255, translateX = 0  },
--     ['50'] = { fontalpha = 0,   translateX = 10 },
--     to     = { fontalpha = 255, translateX = 0  }
--   })
--   :on( '50', function() label:text( 'next' ):update() end )
--   :onfinish( function( self ) print( self.playState ) end )
--
-- fade:play()
--
-- @submodule meter.animate
-- @author F4Jonatas
-- @license GPL v2.0 License
-- @release 0.1.0

local timer = require( 'timer' )

local okEasing, easings = pcall( require, 'tween.easing' )
assert( okEasing, 'Missing dependency: tween.easing\n' .. tostring( easings ))



--- Module table.
-- `interval` is the time between two frames, in milliseconds. A new value is
-- used the next time an animation is played.
local module = { interval = 16 }

--- Running animations, in the order they were played.
local running = {}

local driver         -- timer of the frames
local driverInterval -- interval `driver` was created with



--- Animation instance.
-- @table M
-- @field meter (table) Target meter instance
-- @field duration (number) Duration of one run, in milliseconds
-- @field easing (function) Easing used between each pair of keyframes
-- @field playState (string) `"idle"`, `"running"`, `"paused"` or `"finished"`
-- @field playbackRate (number) 1 going forward, -1 going back
-- @field progress (number) Time fraction of the current run, from 0 to 1 in both
--   directions. It is not eased and does not count the delay
-- @field delayTime (number) Delay before the animation starts
-- @field fromValues (table) Values of the first keyframe
-- @field toValues (table) Values of the last keyframe
-- @field current (table) Last values applied to the meter
local M = {}
M.__index = M



local function report( message )
	print.error( '[animate] ' .. tostring( message ))
end



--- Call a function of the skin without letting its error stop the frames.
local function guard( callback, self )
	local ok, message = xpcall( callback, debug.traceback, self )

	if not ok then
		report( message )
	end
end



local function remove( self )
	for index = #running, 1, -1 do
		if running[ index ] == self then
			table.remove( running, index )
		end
	end
end



local function stopDriver()
	if driver and #running == 0 then
		driver:cancel()
	end
end



--- Position of a keyframe name: `from`, `to` or a percent written as a string.
-- A number is refused, as `keyframes` would read it as an array.
local function offsetOf( name )
	if name == 'from' then
		return 0

	elseif name == 'to' then
		return 1
	end

	local percent = type( name ) == 'string' and tonumber( name )

	if not percent or percent < 0 or percent > 100 then
		error( '[animate] invalid keyframe: ' .. tostring( name ) .. ' (use "from", "to" or "0" to "100")', 3 )
	end

	return percent / 100
end



--- Turn the keyframes into one list of points for each property.
local function compile( self )
	local from, to = self.fromValues, self.toValues
	local frames = { { 0, from }, { 1, to } }
	local tracks = {}

	for offset, attributes in pairs( self.middle ) do
		frames[ #frames + 1 ] = { offset, attributes }
	end

	table.sort( frames, function( a, b ) return a[1] < b[1] end )

	for _, frame in ipairs( frames ) do
		for key, value in pairs( frame[2] ) do
			if from[ key ] == nil or to[ key ] == nil then
				error( '[animate] "' .. tostring( key ) .. '" must be in the first and in the last keyframe', 3 )
			end

			local number = tonumber( value )

			if not number then
				error( '[animate] "' .. tostring( key ) .. '" is not a number: ' .. tostring( value ), 3 )
			end

			local track = tracks[ key ] or {}
			track[ #track + 1 ] = { frame[1], number }
			tracks[ key ] = track
		end
	end

	return tracks
end



--- Value of a property at a position of the timeline, from 0 to 1.
local function sample( track, position, easing )
	if position <= 0 then
		return track[1][2]

	elseif position >= 1 then
		return track[ #track ][2]
	end

	for index = 2, #track do
		local nextPoint = track[ index ]

		if position <= nextPoint[1] then
			local point = track[ index - 1 ]

			if position == nextPoint[1] then
				return nextPoint[2]
			end

			local fraction = ( position - point[1] ) / ( nextPoint[1] - point[1] )

			return easing( fraction, point[2], nextPoint[2] - point[2], 1 )
		end
	end
end



--- Write values on the meter.
-- A method with the name of the property is preferred, first of the instance and
-- then of its base meter. Without one, the meter option is set.
function M:_apply( values )
	local target = self.meter
	local base = target.meter or target

	for key, value in pairs( values ) do
		local number = tonumber( value )

		if number then
			-- Rainmeter does not accept exponents
			local text = ( '%.7f' ):format( number )
			local name = key:lower()

			self.current[ key ] = number

			if type( target[ name ]) == 'function' then
				target[ name ]( target, text )

			elseif type( base[ name ]) == 'function' then
				base[ name ]( base, text )

			else
				base:option( name, text )
			end
		end
	end

	if target.update then
		target:update()
	end
end



function M:_render( position )
	local values = {}

	for key, track in pairs( self.tracks ) do
		values[ key ] = sample( track, position, self.easing )
	end

	self:_apply( values )
end



--- Advance the clock and apply the frame.
-- @return (boolean) `false` while the delay is not over
function M:_advance( dt )
	if self.delayClock < self.delayTime then
		self.delayClock = self.delayClock + dt

		if self.delayClock < self.delayTime then
			return false
		end

		dt = self.delayClock - self.delayTime
		self.delayClock = self.delayTime
	end

	local forward = self.playbackRate > 0

	self.clock = math.max( 0, math.min( self.duration, self.clock + dt * self.playbackRate ))

	local done

	if forward then
		done = self.clock >= self.duration

	else
		done = self.clock <= 0
	end

	local position

	if done then
		position = forward and 1 or 0
		self.progress = 1
		self.playState = 'finished'

	else
		position = self.clock / self.duration
		self.progress = forward and position or 1 - position
	end

	self:_render( position )

	return true
end



--- Call `onupdate` and the points the progress has crossed.
-- @param (number) run - Run the frame belongs to. Nothing is called when a
--   control method started another one in the meantime
local function notify( self, run )
	if self.run ~= run then
		return
	end

	if self.updateCallback then
		guard( self.updateCallback, self )
	end

	for _, point in ipairs( self.points ) do
		if self.run ~= run then
			return
		end

		if not point.fired and self.progress >= point.offset - 1e-9 then
			point.fired = true
			guard( point.callback, self )
		end
	end
end



local function complete( self, run )
	if self.run == run and self.finishCallback then
		guard( self.finishCallback, self )
	end
end



--- One frame of all the running animations.
local function tick( dt )
	local frame = {}

	for _, self in ipairs({ unpack( running ) }) do
		if self.playState == 'running' then
			local step = dt

			-- The first frame after play() does not count the time the script was
			-- busy before it
			if self.fresh then
				self.fresh = false
				step = math.min( dt, driverInterval )
			end

			local run = self.run
			local ok, applied = xpcall( self._advance, debug.traceback, self, step )

			if not ok then
				report( applied )
				self.playState = 'idle'
				remove( self )

			elseif applied then
				frame[ #frame + 1 ] = { self, run, self.playState == 'finished' }
			end
		end
	end

	-- Out of the list before the callbacks, which may play them again
	for _, item in ipairs( frame ) do
		if item[1].playState == 'finished' then
			remove( item[1] )
		end
	end

	for _, item in ipairs( frame ) do
		notify( item[1], item[2] )
	end

	for _, item in ipairs( frame ) do
		if item[3] then
			complete( item[1], item[2] )
		end
	end

	if #frame > 0 then
		rain:bang( '!Redraw' )
	end

	stopDriver()
end



--- Put an animation on the list and make sure the frames are running.
local function add( self )
	remove( self )
	running[ #running + 1 ] = self
	self.fresh = true

	if driver and driverInterval ~= module.interval then
		driver:delete()
		driver = nil
	end

	if not driver then
		driverInterval = module.interval
		driver = timer.every( driverInterval, tick )
	end

	driver:play()
end



--- Set the first keyframe.
-- @param (table) attributes - Property names and values
-- @return (table) Animation instance
function M:from( attributes )
	self.fromValues = attributes
	return self
end



--- Set the last keyframe.
-- @param (table) attributes - Property names and values
-- @return (table) Animation instance
function M:to( attributes )
	self.toValues = attributes
	return self
end



--- Set all the keyframes.
-- The names are `from`, `to` or a percent written as a string (`'0'` is `from`
-- and `'100'` is `to`). The first and the last are required. A keyframe between
-- them may have only some of the properties.
--
-- @param (table) frames - Keyframe names and their values
-- @return (table) Animation instance
function M:keyframes( frames )
	local from, to, middle = nil, nil, {}

	for name, attributes in pairs( frames ) do
		local offset = offsetOf( name )

		if ( offset == 0 and from ) or ( offset == 1 and to ) or middle[ offset ] then
			error( '[animate] keyframe given twice: ' .. name, 2 )
		end

		if offset == 0 then
			from = attributes

		elseif offset == 1 then
			to = attributes

		else
			middle[ offset ] = attributes
		end
	end

	if not from or not to then
		error( '[animate] keyframes need a first and a last one', 2 )
	end

	self.fromValues, self.toValues, self.middle = from, to, middle

	return self
end



--- Set the delay before the animation starts.
-- @param (number) ms - Milliseconds
-- @return (table) Animation instance
function M:delay( ms )
	self.delayTime = ms or 0
	return self
end



--- Set the function called after each frame.
-- It is not called during the delay or while paused.
-- @param (function) callback - Receives the animation
-- @return (table) Animation instance
function M:onupdate( callback )
	self.updateCallback = callback
	return self
end



--- Set the function called when the animation ends.
-- It runs after the last frame of all the animations was applied.
-- @param (function) callback - Receives the animation
-- @return (table) Animation instance
function M:onfinish( callback )
	self.finishCallback = callback
	return self
end



--- Add a function called once in each run, when the progress reaches a point.
-- @param (string) point - `'0'` to `'100'`, or `'from'` and `'to'`
-- @param (function) callback - Receives the animation
-- @return (table) Animation instance
function M:on( point, callback )
	local points = self.points

	points[ #points + 1 ] = { offset = offsetOf( point ), callback = callback, fired = false }
	table.sort( points, function( a, b ) return a.offset < b.offset end )

	return self
end



--- Start the animation from the beginning, whatever its state.
-- @return (table) Animation instance
function M:restart()
	if not self.fromValues or not self.toValues then
		report( 'ignored: missing :from() or :to()' )
		return self
	end

	self.tracks = compile( self )
	self.run = self.run + 1
	self.playbackRate = 1
	self.clock, self.delayClock, self.progress = 0, 0, 0
	self.playState = 'running'

	for _, point in ipairs( self.points ) do
		point.fired = false
	end

	self:_render( 0 )
	add( self )

	return self
end



--- Start the animation, or resume it when paused.
-- A finished animation starts over. Nothing happens while it is running.
-- @return (table) Animation instance
function M:play()
	if self.playState == 'paused' then
		self.playState = 'running'
		add( self )

	elseif self.playState ~= 'running' then
		self:restart()
	end

	return self
end



--- Stop keeping the current values.
-- @return (table) Animation instance
function M:pause()
	if self.playState == 'running' then
		self.playState = 'paused'
		remove( self )
		stopDriver()
	end

	return self
end



--- Stop and put the meter back on the first keyframe.
-- @return (table) Animation instance
function M:cancel()
	self.run = self.run + 1
	self.playState = 'idle'
	self.playbackRate = 1
	self.clock, self.delayClock, self.progress = 0, 0, 0

	remove( self )
	stopDriver()

	if self.fromValues then
		self:_apply( self.fromValues )
	end

	return self
end



--- Go back from the current point, without delay, and start.
-- `progress` goes from 0 to 1 again, starting where the way back is. Nothing
-- happens on an animation that was never played or was cancelled.
-- @return (table) Animation instance
function M:reverse()
	if self.playState == 'idle' then
		return self
	end

	self.run = self.run + 1
	self.playbackRate = -self.playbackRate
	self.progress = 1 - self.progress
	self.delayClock = self.delayTime
	self.playState = 'running'

	-- The points already behind are not called in this run
	for _, point in ipairs( self.points ) do
		point.fired = point.offset < self.progress
	end

	add( self )

	return self
end



--- Jump to the end of the current run and call its functions.
-- The frames are not running for it anymore, so the caller sends the `!Redraw`.
-- @return (table) Animation instance
function M:finish()
	if self.playState == 'finished' then
		return self
	end

	if self.playState == 'idle' then
		if not self.fromValues or not self.toValues then
			report( 'ignored: missing :from() or :to()' )
			return self
		end

		self.tracks = compile( self )
		self.playbackRate = 1

		for _, point in ipairs( self.points ) do
			point.fired = false
		end
	end

	local forward = self.playbackRate > 0

	self.run = self.run + 1
	self.clock = forward and self.duration or 0
	self.delayClock = self.delayTime
	self.progress = 1
	self.playState = 'finished'

	remove( self )
	stopDriver()

	local run = self.run

	self:_render( forward and 1 or 0 )
	notify( self, run )
	complete( self, run )

	return self
end



--- Create an animation. It does nothing until `:play()`.
--
-- @param (table) meter - Target meter instance, or a table with a method for each
--   property
-- @param (number) duration - Milliseconds
-- @param (string|function) [easing="linear"] - Name in `tween.easing`, or a
--   function `( time, begin, change, duration )`
-- @return (table) Animation instance
return setmetatable( module, {
	__call = function( _, meter, duration, easing )
		easing = easing or 'linear'

		if type( easing ) == 'string' then
			easing = easings[ easing:lower() ] or error( '[animate] invalid easing: ' .. easing, 2 )
		end

		if not tonumber( duration ) then
			error( '[animate] duration must be a number, in milliseconds', 2 )
		end

		return setmetatable({
			meter        = meter,
			duration     = math.max( tonumber( duration ), 0 ),
			easing       = easing,
			playState    = 'idle',
			playbackRate = 1,
			progress     = 0,
			current      = {},

			clock      = 0,
			delayTime  = 0,
			delayClock = 0,
			middle     = {},
			points     = {},
			run        = 0
		}, M )
	end
})
