--- Visualizer made of columns of one character.
-- There is one column per audio band. The columns are static text, clipped by
-- the `charts-mask` meter, whose bars and peaks are the only things redrawn on
-- each frame. The character is the `Char` variable, set in the controls panel.
-- The module returns the function that draws one frame.
--
-- The look follows the glyph visualizers of Rainmeter, such as
-- https://github.com/zappingsbrew/amogumation, written from scratch.
--
-- @author F4Jonatas
-- @license GPL v2.0 License

local audio = require( 'audio' )
local cor   = require( 'cor' )
local utf8  = require( 'string.utf8' )

require( 'math.utils' )


--- Number of column meters in the style file.
-- @local (number) METERS
local METERS = 64

--- Colors of the columns, from the lowest band to the highest.
-- @local (table) PALETTE
local PALETTE = {
	{ 255, 0,   136 },
	{ 170, 40,  255 },
	{ 0,   90,  255 },
	{ 0,   217, 255 },
	{ 0,   255, 170 },
}

--- Font size of the character, as a share of the column width.
-- @local (number) FONT_SCALE
local FONT_SCALE = 0.7

--- Lines written to measure the height of a line of the font.
-- @local (number) PROBE_LINES
local PROBE_LINES = 10

--- Decibels added per octave above the lowest band, so the highs, which are
-- weaker in music, still show.
-- @local (number) TILT
local TILT = 3

--- Seconds a peak stays before falling.
-- @local (number) PEAK_HOLD
local PEAK_HOLD = 0.25

--- Heights per second a peak falls.
-- @local (number) PEAK_FALL
local PEAK_FALL = 0.8


local WIDTH  = tonumber( rain:var( 'WIDTH' ))
local HEIGHT = tonumber( rain:var( 'HEIGHT' ))
local BANDS  = math.clamp( tonumber( rain:var( 'Bands' )), 1, METERS )
local COLUMN = WIDTH / BANDS

--- Decibels of the tilt of each band.
-- @local (table) tilts
local tilts = {}

--- Levels, peaks and hold time of each column, from 0 to 1.
-- @local (table) columns
local columns = {}

do
	local lowest  = tonumber( rain:var( 'FreqMin' ))
	local highest = tonumber( rain:var( 'FreqMax' ))
	local octaves = math.log( highest / lowest ) / math.log( 2 )

	for index = 1, BANDS do
		tilts[ index ]   = TILT * octaves * ( index - 1 ) / BANDS
		columns[ index ] = { level = 0, peak = 0, hold = 0 }
	end
end

local reference = audio.reference()

--- Character drawn, as a code point, and the height of one of its lines.
local code, pitch



--- Color of a column, blended along the palette.
-- @param (number) index - Column, from 1 to `BANDS`.
-- @return (string) Color as `r,g,b`.
local function columnColor( index )
	local place = ( index - 1 ) / math.max( BANDS - 1, 1 ) * ( #PALETTE - 1 )
	local first = math.min( math.floor( place ) + 1, #PALETTE - 1 )
	local color = cor.mix( PALETTE[ first ], PALETTE[ first + 1 ], place - first + 1 )

	return ( '%.0f,%.0f,%.0f' ):format( color[1], color[2], color[3] )
end



--- Writes `lines` lines of the character in every column in use.
-- @param (number) lines - Number of lines.
local function write( lines )
	local text = ( utf8.char( code ) ..'#CRLF#' ):rep( lines - 1 ) .. utf8.char( code )

	for index = 1, BANDS do
		rain:bang( 'setOption', 'charts'.. index, 'Text', text )
		rain:bang( 'updateMeter', 'charts'.. index )
	end
end



--- Places and colors the columns. Done once.
local function arrange()
	for index = 1, BANDS do
		local name = 'charts'.. index

		rain:bang( 'setOption', name, 'X', ( '%.3f' ):format(( index - 0.5 ) * COLUMN ))
		rain:bang( 'setOption', name, 'FontColor', columnColor( index ))
		rain:bang( 'setOption', name, 'FontSize', ( '%.2f' ):format( COLUMN * FONT_SCALE ))
	end
end



--- Follows the character of the controls panel. A new one is first written in
-- `PROBE_LINES` lines, and once its height is known, in as many as fill the
-- skin.
-- @return (boolean) `true` when the columns are ready to be clipped.
local function prepare()
	local chosen = tonumber( rain:var( 'Char' )) or 0x26AB

	if chosen ~= code then
		if not code then arrange() end

		code  = chosen
		pitch = nil
		write( PROBE_LINES )
	end

	if pitch then return true end

	local height = tonumber( rain:var( '[&charts1:H]' )) or 0
	if height <= 0 then return false end

	pitch = height / PROBE_LINES
	write( math.ceil( HEIGHT / pitch ))
	return true
end



--- Path of the mask made of the given rectangles. They are joined along the
-- bottom edge, which adds no area.
-- @param (table) parts - `lineTo` segments of the rectangles.
-- @return (string) Path definition.
local function maskPath( parts )
	local bottom = ( '%.3f' ):format( HEIGHT )

	return '0,'.. bottom ..' | lineTo 0,'.. bottom .. table.concat( parts )
		..' | lineTo '.. WIDTH ..','.. bottom ..' | closePath 1'
end



--- Adds a rectangle that spans one column to the parts of a mask.
-- @param (table) parts - `lineTo` segments of the rectangles.
-- @param (number) index - Column.
-- @param (number) top - Upper edge.
-- @param (number) bottom - Lower edge.
local function addRectangle( parts, index, top, bottom )
	local left, right = ( index - 1 ) * COLUMN, index * COLUMN

	parts[ #parts + 1 ] = (
		' | lineTo %.3f,%.3f | lineTo %.3f,%.3f | lineTo %.3f,%.3f | lineTo %.3f,%.3f | lineTo %.3f,%.3f | lineTo %.3f,%.3f'
	):format( left, HEIGHT, left, top, right, top, right, bottom, left, bottom, left, HEIGHT )
end



--- `true` while the columns drawn on screen may have some height.
-- @local (boolean) raised
local raised = false



--- Draws one frame. Meant to be called from `rain:update`.
-- While the radio is not playing it returns at once, after one last frame
-- that empties the columns.
-- @param (boolean) playing - Whether the radio is playing.
-- @param (number) dt - Seconds since the last frame.
return function( playing, dt )
	if not prepare() then return end
	if not playing and not raised then return end
	raised = playing

	local levels = {}

	if playing then
		for index = 1, BANDS do
			local decibels = audio.decibels( '[&charts-band'.. index ..']' )
			levels[ index ] = decibels and decibels + tilts[ index ]
		end
	end

	local auto = tonumber( rain:var( 'AutoGain' )) ~= 0 and playing
	local top  = reference( levels, BANDS, nil, auto, dt )
	local rows = math.floor( HEIGHT / pitch )

	local bars, peaks = {}, {}

	for index = 1, BANDS do
		local column = columns[ index ]
		column.level = levels[ index ] and math.clamp( audio.level( levels[ index ], top ), 0, 1 ) or 0

		if not playing then
			column.peak, column.hold = 0, 0

		elseif column.level >= column.peak then
			column.peak, column.hold = column.level, PEAK_HOLD

		elseif column.hold > 0 then
			column.hold = column.hold - dt

		else
			column.peak = math.max( column.level, column.peak - PEAK_FALL * dt )
		end

		-- Both heights snap to whole characters.
		local bar  = math.floor( column.level * rows + 0.5 )
		local peak = math.floor( column.peak  * rows + 0.5 )

		if bar > 0 then
			addRectangle( bars, index, HEIGHT - bar * pitch, HEIGHT )
		end

		if peak > bar then
			addRectangle( peaks, index, HEIGHT - peak * pitch, HEIGHT - ( peak - 1 ) * pitch )
		end
	end

	rain:bang( 'setOption', 'charts-mask', 'bars',  maskPath( bars ))
	rain:bang( 'setOption', 'charts-mask', 'peaks', maskPath( peaks ))
	rain:bang( 'updateMeter', 'charts-mask' )
end
