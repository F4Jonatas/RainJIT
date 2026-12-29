-- SPDX-License-Identifier: GPL-2.0-only
--
-- RainJIT-AudioWave
-- Copyright (C) 2026 F4Jonatas
--
-- This program is free software; you can redistribute it and/or modify
-- it under the terms of the GNU General Public License as published by
-- the Free Software Foundation; version 2 of the License.
--
-- This program is distributed in the hope that it will be useful,
-- but WITHOUT ANY WARRANTY; without even the implied warranty of
-- MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
-- GNU General Public License for more details.
--
-- You should have received a copy of the GNU General Public License
-- along with this program; if not, see
-- <https://www.gnu.org/licenses/old-licenses/gpl-2.0.html>.


--- Settings panel logic for RainJIT-AudioWave.
-- Handles the +/- buttons, the presets and the persistence of every value.
-- Values are applied live to the main skin when possible, and written to
-- `@Resources\Settings.inc`. Parameters that Rainmeter reads only at load time
-- (the FFT/analysis options) trigger a refresh of the main skin.
-- @module Controls
-- @author F4Jonatas
-- @license GPL-2.0-only


local depot  = require( 'depot' )
local utf8   = require( 'string.utf8' )
local meter  = require( 'meter' )
local glass  = require( 'glass' )

local dp     = depot( 'root', rain:absPath('#@#depot/#CURRENTCONFIG#/../main.depot' ))
local volume = dp:get( 'volume', 100 )



--- Number of lobe pairs (bands) in the main skin.
local LOBES = 5

--- Suffix of the main skin config, relative to the root config.
local MAIN_SUFFIX = '\\Radio.net'

--- Target frequencies (Hz) used by the presets to pick each lobe's band.
local TARGET_FREQS = { 51, 83, 135, 281, 747 }

--- Metadata of every adjustable parameter.
-- `min`/`max`: limits; `step`: increment; `dec`: decimals;
-- `pow2`: double/halve instead of adding a step;
-- `switch`: 0 or 1, shown as Off/On;
-- `choices`: names the value alternates between;
-- `glyph`: the choice is a code point, shown as its character;
-- `hidden`: has no label in the panel;
-- `static`: the main skin must be refreshed after a change.
-- @table PARAMS
local PARAMS = {
	FFTSize     = { min = 256, max = 8192, pow2 = true, dec = 0, static = true },
	FFTOverlap  = { min = 0, step = 128, dec = 0, static = true },
	Bands       = { min = 8, max = 64, step = 2, dec = 0, static = true },
	Sensitivity = { min = 20, max = 100, step = 5, dec = 0, static = true },
	FFTAttack   = { min = 0, max = 500, step = 10, dec = 0, static = true },
	FFTDecay    = { min = 0, max = 1000, step = 25, dec = 0, static = true },
	LobeW       = { min = 30, max = 140, step = 4, dec = 0 },
	CoreRatio   = { min = 0.5, max = 1.0, step = 0.05, dec = 2 },
	AutoGain    = { min = 0, max = 1, dec = 0, switch = true },
	Style       = { choices = { 'Classic', 'Dynamic', 'Charts' }, static = true },
	Char        = { glyph = true, choices = {
		'0x26AB', '0x25CF', '0x25CB', '0x25EF', '0x25A0', '0x25FC', '0x25FE', '0x2314', '0x2666',
		'0x2662', '0x2665', '0x26A1', '0x266B', '0x26CA', '0x26CF', '0x26DB', '0x26DA', '0x0D9E',
	} },
	BandsClassic = { dec = 0, hidden = true },
	BandsDynamic = { dec = 0, hidden = true },
	BandsCharts  = { dec = 0, hidden = true },
	LobeBands    = { dec = 0, hidden = true },
}

for index = 1, LOBES do
	PARAMS[ 'Idx'  .. index ]  = { min = 0, step = 1, dec = 0 }
	PARAMS[ 'Gain' .. index ]  = { min = 0.2, max = 8, step = 0.1, dec = 1 }
	PARAMS[ 'Max'  .. index ]  = { min = 10, max = 250, step = 5, dec = 0 }
end


--- Default values (must match `@Resources\Settings.inc`).
-- @table DEFAULTS
local DEFAULTS = {
	FFTSize = 2048,
	FFTOverlap = 1536,
	Bands = 24,
	Sensitivity = 20,
	FFTAttack = 10,
	FFTDecay = 425,
	LobeW = 30,
	CoreRatio = 0.85,
	AutoGain = 1,
	Style = 'Dynamic',
	Char = '0x26AB',
	BandsClassic = 24,
	BandsDynamic = 24,
	BandsCharts = 40,
	LobeBands = 24,
}

local DEFAULT_IDX  = { 5, 7, 8, 10, 22 }
local DEFAULT_GAIN = { 1.3, 1.6, 1.6, 1.9, 1.8 }
local DEFAULT_MAX  = { 35, 40, 30, 25, 18 }

for index = 1, LOBES do
	DEFAULTS[ 'Idx'  .. index ]  = DEFAULT_IDX[ index ]
	DEFAULTS[ 'Gain' .. index ]  = DEFAULT_GAIN[ index ]
	DEFAULTS[ 'Max'  .. index ]  = DEFAULT_MAX[ index ]
end

--- Analysis presets (the Update rate is edited manually in the skin file).
-- @table PRESETS
local PRESETS = {
	low = {
		FFTSize = 1024,
		FFTOverlap = 0,
		Bands = 12,
		Sensitivity = 60,
		FFTAttack = 40,
		FFTDecay = 200
	},

	balanced = {
		FFTSize = 2048,
		FFTOverlap = 1024,
		Bands = 24,
		Sensitivity = 60,
		FFTAttack = 40,
		FFTDecay = 200
	},

	high = {
		FFTSize = 4096,
		FFTOverlap = 2048,
		Bands = 32,
		Sensitivity = 60,
		FFTAttack = 40,
		FFTDecay = 200
	}
}

local state        = {}
local ready        = false
local mainConfig   = ''
local settingsFile = ''



if dp:get( 'glass', true ) then
	glass( rain.hwnd, { effect = 'acrylic', corners = 'round' } )
end



--- Round a number to a given number of decimals.
-- @param (number) x - value
-- @param (number) dec - decimals
-- @return (number) rounded value
local function round( x, dec )
	local m = 10 ^ dec
	return math.floor( x * m + 0.5 ) / m
end



--- Clamp a number between optional limits.
-- @param (number) x - value
-- @param (number) [lo] - lower limit
-- @param (number) [hi] - upper limit
-- @return (number) clamped value
local function clamp( x, lo, hi )
	if lo and x < lo then x = lo end
	if hi and x > hi then x = hi end
	return x
end



--- Format a parameter value with its own number of decimals.
-- @param (string) name - parameter name
-- @param (number) value - value
-- @return (string) formatted value
local function fmt( name, value )
	if PARAMS[ name ].choices then
		return value
	end

	return string.format( '%.' .. PARAMS[ name ].dec .. 'f', value )
end



--- Format a frequency in Hz for the labels.
-- @param (number) f - frequency in Hz
-- @return (string) text such as "281" or "1.5k"
local function fmtFreq( f )
	if f < 1000 then
		return string.format( '%.0f', f )
	end

	return string.format( '%.1fk', f / 1000 )
end



--- Frequency (Hz) of a band index: FreqMin * (FreqMax / FreqMin) ^ (idx / bands).
-- @param (number) idx - band index
-- @param (number) bands - number of bands
-- @return (number) frequency in Hz
local function idxToFreq( idx, bands )
	return state.FreqMin * ( state.FreqMax / state.FreqMin ) ^ ( idx / bands )
end



--- Nearest band index for a frequency.
-- @param (number) freq - frequency in Hz
-- @param (number) bands - number of bands
-- @return (number) band index in 0..bands-1
local function freqToIdx( freq, bands )
	local idx = math.floor(
		bands * math.log( freq / state.FreqMin ) /
		math.log( state.FreqMax / state.FreqMin ) + 0.5
	)

	return clamp( idx, 0, bands - 1 )
end


--- Dynamic upper limit of a parameter.
-- @param (string) name - parameter name
-- @return (number|nil) upper limit
local function limitMax( name )
	if name == 'FFTOverlap' then
		return math.max( 0, state.FFTSize - 128 )

	elseif name:match( '^Idx%d+$' ) then
		return state.LobeBands - 1
	end

	return PARAMS[ name ].max
end



--- Apply a value: update local state, the main skin (live) and Settings.inc.
-- @param (string) name parameter name
-- @param (number) value new value
local function commit( name, value )
	local v = fmt( name, value )
	local n = name:match( '^Idx(%d+)$' )
	state[ name ] = PARAMS[ name ].choices and v or tonumber( v )

	rain:bang( 'setVariable', name, v )
	rain:bang( 'setVariable', name, v, mainConfig )
	rain:bang( 'writeKeyValue', 'Variables', name, v, settingsFile )

	if n then
		rain:bang( 'setOption', 'Band' .. n, 'BandIdx', v, mainConfig )
		rain:bang( 'updateMeasure', 'Band' .. n, mainConfig )
	end
end



--- Move the lobes to a band count, keeping each one on the same frequency.
-- @param (number) bands - new number of bands
local function remapLobes( bands )
	if bands == state.LobeBands then return end

	for n = 1, LOBES do
		local f = idxToFreq( state[ 'Idx' .. n ], state.LobeBands )
		commit( 'Idx' .. n, freqToIdx( f, bands ))
	end

	commit( 'LobeBands', bands )
end



--- Refresh every value label of the panel.
local function refreshUI()
	for name, p in pairs( PARAMS ) do
		local text = fmt( name, state[ name ])
		if p.glyph then
			text = utf8.char( tonumber( state[ name ]))

		elseif p.switch then
			text = state[ name ] == 1 and 'On' or 'Off'

		elseif name:match( '^Idx%d+$' ) then
			text = text .. ' (' .. fmtFreq( idxToFreq( state[ name ], state.LobeBands )) .. ')'
		end

		if not p.hidden then
			rain:bang( 'setOption', 'Val' .. name, 'Text', text )
		end
	end

	rain:bang( 'updateMeterGroup', 'Values' )
	rain:bang( 'redraw' )
end



--- Called by Rainmeter when the measure is created.
function rain:init()
	mainConfig    = rain:var( 'ROOTCONFIG' ) .. MAIN_SUFFIX
	settingsFile  = rain:absPath( '../inc/settings.inc' )
	state.FreqMin = rain:var( 'FreqMin' ) or 40
	state.FreqMax = rain:var( 'FreqMax' ) or 14000

	for name in pairs( PARAMS ) do
		state[ name ] = rain:var( name ) or DEFAULTS[ name ]
	end

	-- `rain:var` turns the code point into a number.
	state.Char = ( '0x%04X' ):format( tonumber( state.Char ))
end



--- Called by Rainmeter on every skin update; fills the labels once.
-- @return (number) always 0
function rain:update()
	if not ready then
		ready = true
		refreshUI()
	end
end



--- Increase or decrease a parameter by one step.
-- @param (string) name parameter name (for example "Gain1")
-- @param (number) dir +1 to increase, -1 to decrease
function Adjust( name, dir )
	local p = PARAMS[ name ]
	if not p then
		return
	end

	local cur = state[ name ]
	local new

	if p.pow2 then
		new = ( dir > 0 ) and ( cur * 2 ) or ( cur / 2 )
	else
		new = cur + dir * p.step
	end


	new = round( clamp( new, p.min, limitMax( name )), p.dec )
	if new == cur then return end
		commit( name, new )

		if name == 'FFTSize' then
			-- The overlap must stay below the FFT size.
			local maxOverlap = math.max(0, new - 128)
			if state.FFTOverlap > maxOverlap then
				commit('FFTOverlap', maxOverlap)
			end

		elseif name == 'Bands' then
			-- Each style keeps its own number of bands.
			commit( 'Bands' .. state.Style, new )
			if state.Style ~= 'Charts' then remapLobes( new ) end
		end


		if p.static then
			rain:bang( 'refresh', mainConfig )
		end

		refreshUI()
end



--- Turn a switch parameter on or off, or move to the next choice.
-- @param (string) name parameter name (for example "AutoGain" or "Style")
function Toggle( name )
	local p = PARAMS[ name ]
	if not ( p and ( p.switch or p.choices )) then
		return
	end

	local new = state[ name ] == 1 and 0 or 1

	if p.choices then
		local current = 0
		for index, choice in ipairs( p.choices ) do
			if choice == state[ name ] then current = index end
		end

		new = p.choices[ current % #p.choices + 1 ]
	end

	commit( name, new )

	if name == 'Style' then
		local bands = state[ 'Bands' .. new ]
		commit( 'Bands', bands )
		if new ~= 'Charts' then remapLobes( bands ) end
	end

	if p.static then
		rain:bang( 'refresh', mainConfig )
	end

	refreshUI()
end



--- Apply an analysis preset and re-map every lobe to its target frequency.
-- @tparam string key "low", "balanced" or "high"
function Preset( key )
	local preset = PRESETS[ key ]
	if not preset then return end
	for name, value in pairs( preset ) do
		commit( name, value )
	end

	commit( 'Bands' .. state.Style, preset.Bands )
	commit( 'LobeBands', preset.Bands )

	for n = 1, LOBES do
		commit( 'Idx' .. n, freqToIdx( TARGET_FREQS[n], preset.Bands ))
	end

	rain:bang( 'refresh', mainConfig )
	refreshUI()
end



--- Restore every parameter to its default value.
function Reset()
	for name, value in pairs( DEFAULTS ) do
		commit( name, value )
	end

	rain:bang( 'refresh', mainConfig )
	refreshUI()
end
