--- Levels of the audio bands, shared by the visualizers.
-- The audio measure covers `Sensitivity + Headroom` decibels, and only the
-- loudest `Sensitivity` of them are drawn.
--
-- @module audio
-- @author F4Jonatas
-- @license GPL v2.0 License


--- Decibel range drawn.
-- @local (number) SENSITIVITY
local SENSITIVITY = rain:var( 'Sensitivity' )

--- Extra decibels the audio measure covers below the drawn range, so a low
-- volume doesn't cut the signal.
-- @local (number) HEADROOM
local HEADROOM = rain:var( 'Headroom' )

--- Decibels per second the automatic reference falls after a loud moment.
-- @local (number) RELEASE
local RELEASE = 3

local audio = {}



--- Level of a band in decibels.
-- @param (string) band - Section variable of the band.
-- @return (number|nil) Decibels (0 is full scale), or `nil` below the range.
function audio.decibels( band )
	local raw = tonumber( rain:var( band )) or 0
	if raw <= 0 then return nil end

	return ( raw - 1 ) * ( SENSITIVITY + HEADROOM )
end



--- Position of a level in the drawn range.
-- @param (number) decibels - Level of a band.
-- @param (number) top - Decibels drawn as 1.
-- @return (number) 0 at the bottom of the range, 1 at `top`, not limited.
function audio.level( decibels, top )
	return 1 + ( decibels - top ) / SENSITIVITY
end



--- Creates the reference of an automatic gain: it rises at once to the point
-- where the loudest band just reaches its maximum, and falls slowly after that.
-- @return (function) `top( levels, count, gains, auto, dt )`, which returns the
--   decibels to draw as 1. `levels` holds the decibels of bands 1 to `count`,
--   `nil` when silent, `gains` their multipliers, or `nil` for 1, and `dt` the
--   seconds since the last frame. With `auto` false, it is full scale.
function audio.reference()
	local reference = -HEADROOM

	return function( levels, count, gains, auto, dt )
		if not auto then
			reference = -HEADROOM
			return 0
		end

		reference = math.max( reference - RELEASE * dt, -HEADROOM )

		for index = 1, count do
			if levels[ index ] then
				local gain = gains and gains[ index ] or 1
				reference = math.max( reference, levels[ index ] + SENSITIVITY * ( 1 - 1 / gain ))
			end
		end

		return reference
	end
end


return audio
