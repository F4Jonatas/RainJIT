--- Audio visualizer made of lens-shaped lobes.
-- Reads the audio bands from a Rainmeter audio measure and, on every
-- change, redraws each lobe as two nested lens paths (outer and core)
-- on the `body` meter, with the amplitude driven by the band level.
--
-- @author F4Jonatas
-- @license GPL v2.0 License

local measure = require( 'measure' )
local meter   = require( 'meter' )
local depot   = require( 'depot' )

require( 'math.utils' )


local dp     = depot()
local volume = dp:get( 'volume', 100 )


local lobeW     = rain:var( 'lobeW' )
local coreW     = rain:var( 'coreW' )
local coreRatio = rain:var( 'coreRatio' )

local audiolevel = measure( 'measureaudio' )


--- Vertical center of every lens path.
-- @local (number) CENTER_Y
local CENTER_Y = rain:var( 'CENTER_Y' )

--- Number of lobes drawn on each side.
-- @local (number) LOBE_COUNT
local LOBE_COUNT = 5

--- Format of one bezier segment of a lens path.
-- @local (string) CURVE_FORMAT
local CURVE_FORMAT = 'curveTo %.3f,%.3f,%.3f,%.3f,%.3f,%.3f'

--- Format of a whole lens path: start point, four curves and the closing command.
-- @local (string) LENS_FORMAT
local LENS_FORMAT = table.concat({
	'%.3f,%.3f',
	CURVE_FORMAT,
	CURVE_FORMAT,
	CURVE_FORMAT,
	CURVE_FORMAT,
	'closePath 1'
}, ' | ' )

local background = meter( 'body' )



--- Builds a "lens" path (four bezier curves) from its center, width and amplitude.
-- @param (number) cx - Horizontal center.
-- @param (number) cy - Vertical center.
-- @param (number) w - Half width of the lens.
-- @param (number) amp - Vertical amplitude of the lens.
-- @return (string) Path definition, ready to be used as a shape option.
local function lensPath( cx, cy, w, amp )
	return LENS_FORMAT:format(
		cx - w, cy,
		cx,     cy - amp, cx - w * 0.55, cy, cx - w * 0.4, cy - amp,
		cx + w, cy,       cx + w * 0.4,  cy - amp, cx + w * 0.55, cy,
		cx,     cy + amp, cx + w * 0.55, cy, cx + w * 0.4, cy + amp,
		cx - w, cy,       cx - w * 0.4,  cy + amp, cx - w * 0.55, cy
	)
end



--- Lobe definitions, from 1 to `LOBE_COUNT`.
-- Each entry holds the band variable, its gain and maximum amplitude,
-- the left/right centers and the option names of the left/right paths.
-- @local (table) lobes
local lobes = {}

for index = 1, LOBE_COUNT do
	lobes[ index ] = {
		band    = '[&band'.. index ..']',
		gain    = rain:var( 'gain'.. index ),
		max     = rain:var( 'max'.. index ),
		centerL = rain:var( 'c'.. index ..'l' ),
		centerR = rain:var( 'c'.. index ..'r' ),
		nameL   = 'lobe'.. index ..'l',
		nameR   = 'lobe'.. index ..'r',
	}
end



--- Sets the outer and core paths of one lobe side on the `body` meter,
-- using unique option names derived from `name`.
-- @param (string) name - Option name prefix, unique per lobe side.
-- @param (number) cx - Horizontal center of the lobe side.
-- @param (number) amp - Vertical amplitude of the outer path.
local function setPaths( name, cx, amp )
	background:option( name ..'outer', lensPath( cx, CENTER_Y, lobeW, amp ))
	background:option( name ..'core',  lensPath( cx, CENTER_Y, coreW, amp * coreRatio ))
end




--- Redraws every lobe whenever the audio measure changes.
-- @param (table) self - The measure that changed.
-- @param (table) event - The change event.
audiolevel:event( 'change', function( self, event )
	for index = 1, #lobes do
		local lobe  = lobes[ index ]
		local level = rain:var( lobe.band )
		local amp   = math.clamp( level * lobe.gain, 0, 1 ) * lobe.max

		setPaths( lobe.nameL, lobe.centerL, amp )
		setPaths( lobe.nameR, lobe.centerR, amp )
	end

	background:update()
end )
