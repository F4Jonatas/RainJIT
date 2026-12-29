
--- Fan of the Stack skin, as in macOS: a gently curved line of tilted icons,
-- each with its name in a white pill.
--
-- @module layouts.fan
-- @author F4Jonatas
-- @license GPL v2.0 License

local cor = require( 'cor' )

local PAGE = 8
local TILT = 1.6  -- degrees added by each item



--- Places of the fan.
-- @tparam table env Tile, screen and drawing helpers of the panel script.
-- @treturn table Layout of the style.
return function( env )
	local S, tile, area, ICON = env.scale, env.tile, env.area, env.icon
	local rowH, pillH, pad = 40 * S, 22 * S, 10 * S
	local space, gap, curve = 8 * S, 6 * S, 0.8 * S
	local maxText, headH = 130 * S, 20 * S
	local maxPill = maxText + 2 * pad

	local room = env.up and tile.y - area.top or area.bottom - tile.y - tile.h
	local fits = math.floor(( room - gap - env.edge - ( env.total > PAGE and headH or 0 )) / rowH )
	local page = math.min( env.total, PAGE, math.max( 1, fits ))

	local x0 = env.clamp( tile.x + tile.w / 2, area.left + env.edge + ICON, area.right - env.edge - ICON )
	-- Side of the names: left of the icons while there is room
	local side = x0 - ICON / 2 - space - maxPill >= area.left + env.edge and -1 or 1
	-- The line bends away from the names
	local bend = -side
	local vertical = env.up and 1 or -1


	local function center( index )
		local y = env.up
			and tile.y - gap - ( index - 0.5 ) * rowH
			or  tile.y + tile.h + gap + ( index - 0.5 ) * rowH
		local x = x0 + bend * curve * ( index - 1 ) ^ 2

		return env.clamp( x, area.left + env.edge + ICON / 2, area.right - env.edge - ICON / 2 ), y
	end


	local bounds = {}

	for index = 1, math.max( 1, page ) do
		local x, y = center( index )
		local far = x + side * ( ICON / 2 + space + maxPill )
		local lean = ( ICON / 2 + space + maxPill ) * math.sin( math.rad( TILT * ( index - 1 )))

		bounds[ #bounds + 1 ] = {
			x = math.min( far, x - ICON / 2 ), y = y - ICON / 2 - lean,
			w = math.abs( far - x ) + ICON / 2, h = ICON + 2 * lean
		}
	end

	-- Title pill past the last item: only when there is something to say
	local note = env.total > page or env.total == 0
	local headX, headY = center( page + 1 )
	headY = headY + vertical * ( rowH - headH ) / 2

	if note then
		bounds[ #bounds + 1 ] = { x = headX - 80 * S, y = headY - headH, w = 160 * S, h = 2 * headH }
	end


	return {
		page     = page,
		step     = 1,
		start    = { x = tile.x + tile.w / 2, y = tile.y + tile.h / 2 },
		ease     = 'outCubic',
		duration = 0.3,
		stagger  = 0.03,
		bounds   = bounds,

		-- Pills fit the names, so the places change with the page
		places = function( offset )
			local places = {}

			for index = 1, page do
				local x, y = center( index )
				local angle = bend * vertical * TILT * ( index - 1 )
				local text, clipped = env.measure( env.name( offset + index )), false

				if text > maxText then
					text, clipped = maxText, true
				end

				local pillW = text + 2 * pad
				local distance = side * ( ICON / 2 + space + pillW / 2 )
				local pillX = x + distance * math.cos( math.rad( angle ))
				local pillY = y + distance * math.sin( math.rad( angle ))

				places[ index ] = {
					icon  = { x = x, y = y, angle = angle },
					label = {
						x = pillX, y = pillY, w = clipped and maxText or nil, clip = 1,
						align = 'CenterCenter', color = '34,34,38', angle = angle
					},
					cell  = {
						x = pillX, y = pillY, w = pillW, h = pillH, radius = pillH / 2, angle = angle,
						idle = { 250, 250, 252, 240 }, over = '196,220,255,255'
					},
					hit   = { w = ICON, h = ICON }
				}
			end

			return places
		end,


		decor = function( alpha, state )
			if not note then
				return
			end

			local text = env.total == 0 and env.title .. ' - empty'
				or string.format( '%d-%d / %d', state.offset + 1, state.offset + page, env.total )
			local width = env.measure( text ) + 2 * pad

			env.set( 'panel', 'x', env.left( headX - width / 2 ))
			env.set( 'panel', 'y', env.top( headY - headH / 2 ))
			env.set( 'panel', 'shape', env.rectangle( 0, 0, width, headH, headH / 2, cor.fade( '0,0,0', alpha, 170 )))
			env.show( 'panel', true )
			env.text( 'header', text, headX, headY, alpha, '255,255,255' )
		end
	}
end
