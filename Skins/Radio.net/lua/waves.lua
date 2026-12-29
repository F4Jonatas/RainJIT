--- Audio visualizer made of lens-shaped lobes.
-- Reads the audio bands from the Rainmeter audio measures and redraws each
-- lobe as stacked lens paths on the `body` meter, with the amplitude driven
-- by the band level. There are two styles: Classic draws an outer lens and a
-- core. Dynamic draws color layers that follow the level at their own speed,
-- so the edges change color while the sound changes, and slides the lobes to
-- the middle while the ones there are quiet. Its color layers also stretch:
-- back to where the lobe was while it moves, and sideways while it fades.
-- The shape values of the controls panel are read on every frame. The module
-- returns the function that draws one frame.
--
-- @author F4Jonatas
-- @license GPL v2.0 License

local meter = require( 'meter' )

local audio = require( 'audio' )

require( 'math.utils' )


--- Values set in the controls panel, read again on every frame. `autoGain`
-- makes the lobes follow the loudest recent level instead of full scale, so
-- their size doesn't depend on any volume.
local autoGain, lobeW, coreW, coreRatio

--- Width of the core, as a share of the lobe width.
-- @local (number) CORE_WIDTH
local CORE_WIDTH = 0.8


--- Vertical center of every lens path.
-- @local (number) CENTER_Y
local CENTER_Y = rain:var( 'CENTER_Y' )

--- Number of lobes drawn on each side.
-- @local (number) LOBE_COUNT
local LOBE_COUNT = 5

--- Styles of the animation. Each one lists the layers of a lobe, with the
-- seconds each takes to rise and to fall, and whether the lobes slide. A layer
-- with `trail` stretches: it is the seconds its far end takes to catch up with
-- a moving lobe. The suffix names the path option on the `body` meter. The
-- core comes last and is smaller than the other layers. The colors and the
-- drawing order are in the `style-*.skin.inc` file of the style.
-- @local (table) STYLES
local STYLES = {
	Classic = {
		slide  = false,
		layers = {
			{ suffix = 'outer', attack = 0, decay = 0 },
			{ suffix = 'core',  attack = 0, decay = 0, core = true },
		},
	},

	Dynamic = {
		slide  = true,
		layers = {
			{ suffix = 'blue',  attack = 0,    decay = 0,    trail = 0.06 },
			{ suffix = 'green', attack = 0.05, decay = 0.07, trail = 0.12 },
			{ suffix = 'pink',  attack = 0.12, decay = 0.22, trail = 0.25 },
			{ suffix = 'core',  attack = 0.07, decay = 0.10, core = true },
		},
	},
}

--- Style chosen in the controls panel.
-- @local (table) style
local style = STYLES[ rain:var( 'Style' )] or STYLES.Dynamic

--- Position of the core in the layers of the style.
-- @local (number) CORE
local CORE = #style.layers

--- Level, from 0 to 1, from which a lobe fully holds its place. Below it, the
-- lobes farther from the middle move into its space.
-- @local (number) PRESENT
local PRESENT = 0.3

--- Seconds a lobe takes to get its place back, pushing the others outward.
-- @local (number) PRESENCE_ATTACK
local PRESENCE_ATTACK = 0.1

--- Seconds a quiet lobe takes to give its place away.
-- @local (number) PRESENCE_DECAY
local PRESENCE_DECAY = 0.15

--- How much wider a stretching layer gets after losing all its level, as a
-- share of the lobe width.
-- @local (number) FADE_STRETCH
local FADE_STRETCH = 1.2

--- Seconds the recent peak of a lobe takes to fall, against which its fade is
-- measured.
-- @local (number) PEAK_DECAY
local PEAK_DECAY = 0.8

--- Format of one bezier segment of a lens path.
-- @local (string) CURVE_FORMAT
local CURVE_FORMAT = 'curveTo %.3f,%.3f,%.3f,%.3f,%.3f,%.3f'

--- Format of a whole lens path: start point, six curves and the closing command.
-- @local (string) LENS_FORMAT
local LENS_FORMAT = table.concat({
	'%.3f,%.3f',
	CURVE_FORMAT,
	CURVE_FORMAT,
	CURVE_FORMAT,
	CURVE_FORMAT,
	CURVE_FORMAT,
	CURVE_FORMAT,
	'closePath 1'
}, ' | ' )

local background = meter( 'body' )



--- Builds a "lens" path with a peak at each of two points, so it can be
-- stretched. With both points together it is a plain lens.
-- @param (number) x1 - Horizontal position of the left peak.
-- @param (number) a1 - Vertical amplitude of the left peak.
-- @param (number) x2 - Horizontal position of the right peak.
-- @param (number) a2 - Vertical amplitude of the right peak.
-- @param (number) cy - Vertical center.
-- @param (number) w - Width of each end, from its peak to the tip.
-- @return (string) Path definition, ready to be used as a shape option.
local function lensPath( x1, a1, x2, a2, cy, w )
	local mx = ( x1 + x2 ) / 2

	return LENS_FORMAT:format(
		x1 - w, cy,
		x1,     cy - a1, x1 - w * 0.55, cy,      x1 - w * 0.4,  cy - a1,
		x2,     cy - a2, mx,            cy - a1, mx,            cy - a2,
		x2 + w, cy,      x2 + w * 0.4,  cy - a2, x2 + w * 0.55, cy,
		x2,     cy + a2, x2 + w * 0.55, cy,      x2 + w * 0.4,  cy + a2,
		x1,     cy + a1, mx,            cy + a2, mx,            cy + a1,
		x1 - w, cy,      x1 - w * 0.4,  cy + a1, x1 - w * 0.55, cy
	)
end



--- Lobe definitions, from 1 to `LOBE_COUNT`.
-- Each entry holds the band variable, its gain and maximum amplitude,
-- the left/right centers, the option names of the left/right paths, the
-- current level of each layer, from 0 to 1, the recent peak of the level, how
-- much the lobe holds its place, also from 0 to 1, how far it has moved toward
-- the middle and how far the far end of each stretching layer has.
-- @local (table) lobes
local lobes = {}

for index = 1, LOBE_COUNT do
	lobes[ index ] = {
		band     = '[&band'.. index ..']',
		nameL    = 'lobe'.. index ..'l',
		nameR    = 'lobe'.. index ..'r',
		levels   = { 0, 0, 0, 0 },
		trails   = { 0, 0, 0, 0 },
		peak     = 0,
		presence = 1,
		shift    = 0,
	}
end

--- Horizontal middle of the visualizer, between the two innermost lobes.
-- @local (number) middle
local middle

--- Gain of each lobe.
-- @local (table) gains
local gains = {}



--- Places the lobes side by side for the current lobe width.
local function arrange()
	local first = lobeW + 23

	for index = 1, LOBE_COUNT do
		lobes[ index ].centerL = first + ( index - 1 ) * lobeW
	end

	local inner = lobes[ LOBE_COUNT ].centerL + math.floor( first / 10 ) * 5 + lobeW

	for index = 1, LOBE_COUNT do
		lobes[ index ].centerR = inner + ( LOBE_COUNT - index ) * lobeW
	end

	middle = ( lobes[ LOBE_COUNT ].centerL + inner ) / 2
end



--- Reads the values of the controls panel.
local function readSettings()
	local width = lobeW

	autoGain  = tonumber( rain:var( 'AutoGain' )) ~= 0
	lobeW     = tonumber( rain:var( 'lobeW' ))
	coreW     = lobeW * CORE_WIDTH
	coreRatio = tonumber( rain:var( 'coreRatio' ))

	for index = 1, LOBE_COUNT do
		gains[ index ]     = tonumber( rain:var( 'gain'.. index ))
		lobes[ index ].max = tonumber( rain:var( 'max'.. index ))
	end

	if lobeW ~= width then arrange() end
end



--- Moves a value toward a target at the speed of its direction.
-- @param (number) value - Current value.
-- @param (number) target - Value to reach.
-- @param (number) attack - Seconds to rise.
-- @param (number) decay - Seconds to fall.
-- @param (number) dt - Seconds since the last frame.
-- @return (number) New value.
local function follow( value, target, attack, decay, dt )
	local time = target > value and attack or decay
	if time <= 0 then return target end

	return value + ( target - value ) * ( 1 - math.exp( -dt / time ))
end



--- Sets the paths of every layer of one lobe side on the `body` meter,
-- using unique option names derived from `name`.
-- @param (string) name - Option name prefix, unique per lobe side.
-- @param (number) home - Horizontal center of the lobe side at its place.
-- @param (number) inward - `1` or `-1`, the direction of the middle.
-- @param (table) lobe - Lobe definition.
local function setPaths( name, home, inward, lobe )
	local here = home + inward * lobe.shift

	for index, layer in ipairs( style.layers ) do
		local amp   = lobe.levels[ index ] * lobe.max
		local width = lobeW
		local there = here

		if layer.core then
			amp   = amp * coreRatio
			width = coreW

		elseif layer.trail then
			there = home + inward * lobe.trails[ index ]
			width = lobeW * ( 1 + FADE_STRETCH * math.max( 0, lobe.peak - lobe.levels[ index ]))
		end

		-- The end left behind gets lower the farther it is.
		local tail = amp * width / ( width + math.abs( there - here ))
		local path

		if there < here then
			path = lensPath( there, tail, here, amp, CENTER_Y, width )
		else
			path = lensPath( here, amp, there, tail, CENTER_Y, width )
		end

		background:option( name .. layer.suffix, path )
	end
end




--- Reference of the automatic gain.
-- @local (function) reference
local reference = audio.reference()



--- Moves the lobes into the space of the quiet ones closer to the middle.
-- While the two at the middle are quiet, the next pair meets there and the
-- others follow in line; while that pair is quiet too, the one after it takes
-- the middle, and so on.
local function slide()
	local gap, shift = 1, 0

	for index = LOBE_COUNT - 1, 1, -1 do
		local lobe  = lobes[ index ]
		local inner = index == LOBE_COUNT - 1 and middle or lobes[ index + 1 ].centerL

		gap        = gap * ( 1 - lobes[ index + 1 ].presence )
		shift      = shift + gap * ( inner - lobe.centerL )
		lobe.shift = shift
	end
end



--- `true` while the lobes drawn on screen may have some height.
-- @local (boolean) raised
local raised = false



--- Draws one frame. Meant to be called from `rain:update`.
-- While the radio is not playing it returns at once, after one last frame
-- that flattens the lobes.
-- @param (boolean) playing - Whether the radio is playing.
-- @param (number) dt - Seconds since the last frame.
return function( playing, dt )
	if not playing and not raised then return end
	raised = playing

	readSettings()

	local levels = {}

	if playing then
		for index = 1, #lobes do
			levels[ index ] = audio.decibels( lobes[ index ].band )
		end
	end

	-- Full scale, unless the gain is automatic.
	local top = reference( levels, LOBE_COUNT, gains, autoGain and playing, dt )

	for index = 1, #lobes do
		local lobe   = lobes[ index ]
		local target = 0

		if levels[ index ] then
			target = math.clamp( audio.level( levels[ index ], top ) * gains[ index ], 0, 1 )
		end

		-- The last frame after a stop is flat at once.
		for n, layer in ipairs( style.layers ) do
			lobe.levels[ n ] = playing
				and follow( lobe.levels[ n ], target, layer.attack, layer.decay, dt )
				or 0
		end

		lobe.presence = playing
			and follow( lobe.presence, math.min( lobe.levels[ CORE ] / PRESENT, 1 ),
				PRESENCE_ATTACK, PRESENCE_DECAY, dt )
			or 1

		lobe.peak = playing and follow( lobe.peak, target, 0, PEAK_DECAY, dt ) or 0
	end

	if style.slide then slide() end

	for index = 1, #lobes do
		local lobe = lobes[ index ]

		if not playing then lobe.shift = 0 end

		for n, layer in ipairs( style.layers ) do
			if layer.trail then
				lobe.trails[ n ] = playing
					and follow( lobe.trails[ n ], lobe.shift, layer.trail, layer.trail, dt )
					or 0
			end
		end

		setPaths( lobe.nameL, lobe.centerL, 1, lobe )
		setPaths( lobe.nameR, lobe.centerR, -1, lobe )
	end

	background:update()
end
