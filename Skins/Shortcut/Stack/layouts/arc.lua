
--- Arc of the Stack skin: icons around the tile, each facing away from it, with
-- beams of light and a balloon with the name of the folder. The name of the
-- icon under the mouse shows in a tooltip, on the outer side of the arc.
--
-- @module layouts.arc
-- @author F4Jonatas
-- @license GPL v2.0 License

local cor = require( 'cor' )

local PAGE = 7



--- Places of the arc.
-- @tparam table env Tile, screen and drawing helpers of the panel script.
-- @treturn table Layout of the style.
return function( env )
	local S, tile, area, ICON = env.scale, env.tile, env.area, env.icon
	local radius = 150 * S
	local page = math.min( env.total, PAGE )
	local span = page > 1 and ( page - 1 ) * ICON * 1.28 / radius or 0
	local vertical = env.up and -1 or 1

	local pivotX, pivotY = tile.x + tile.w / 2, tile.y + tile.h / 2
	-- The beams and the balloon start at the edge of the tile, not over it
	local edgeY = env.up and tile.y or tile.y + tile.h


	-- Turn the arc away from the edges of the screen
	local function turn( x )
		return math.asin( env.clamp(( x - pivotX ) / radius, -1, 1 ))
	end

	local lowest  = turn( area.left + env.edge + ICON / 2 ) + span / 2
	local highest = turn( area.right - env.edge - ICON / 2 ) - span / 2
	local middle  = env.clamp( 0, lowest, math.max( lowest, highest ))


	local places, bounds, tips = {}, {}, {}

	for index = 1, page do
		local phi = middle - span / 2 + ( page > 1 and ( index - 1 ) * span / ( page - 1 ) or 0 )
		local x = pivotX + radius * math.sin( phi )
		local y = pivotY + vertical * radius * math.cos( phi )
		local angle = -vertical * math.deg( phi )
		local side = ICON + 8 * S

		places[ index ] = {
			icon = { x = x, y = y, angle = angle },
			cell = {
				x = x, y = y, w = side, h = side, radius = 10 * S, angle = angle,
				idle = { 0, 0, 0, 1 }, over = '255,255,255,45'
			}
		}

		bounds[ #bounds + 1 ] = { x = x - side / 2, y = y - side / 2, w = side, h = side }

		-- Just past the icon, on the line from the tile
		local dx, dy = math.sin( phi ), vertical * math.cos( phi )
		local distance = ICON * 0.62 + 4 * S
		tips[ index ] = { x = x + dx * distance, y = y + dy * distance, dx = dx, dy = dy }
	end


	local balloonH, tip = 22 * S, 7 * S
	local balloonY = edgeY + vertical * ( 4 * S + tip + balloonH / 2 )
	local balloonX = env.clamp( pivotX, area.left + env.edge + 80 * S, area.right - env.edge - 80 * S )

	bounds[ #bounds + 1 ] = { x = balloonX - 100 * S, y = balloonY - balloonH, w = 200 * S, h = 2 * balloonH }


	return {
		page     = page,
		step     = 1,
		start    = { x = pivotX, y = pivotY },
		ease     = 'outBack',
		duration = 0.3,
		stagger  = 0.03,
		bounds   = bounds,

		places = function()
			return places
		end,


		--- Where the tooltip of an icon touches it, and the direction it grows.
		tip = function( index )
			return tips[ index ]
		end,


		decor = function( alpha, state )
			local text = env.title

			if env.total == 0 then
				text = text .. ' - empty'

			elseif env.total > page then
				text = string.format( '%s  %d-%d / %d', text, state.offset + 1, state.offset + page, env.total )
			end

			local width = math.min( env.measure( text ), 180 * S ) + 20 * S
			local color = cor.fade( '24,30,56', alpha, 232 )
			-- Up: the tip is under the balloon. Down: over it
			local meterY = env.up and balloonY - balloonH / 2 or balloonY - balloonH / 2 - tip

			local bodyY = env.up and 0 or tip
			local base  = env.up and balloonH or tip
			local point = env.up and balloonH + tip or 0
			local tipX  = env.clamp( pivotX - ( balloonX - width / 2 ), tip * 2, width - tip * 2 )

			env.set( 'panel', 'x', env.left( balloonX - width / 2 ))
			env.set( 'panel', 'y', env.top( meterY ))
			env.set( 'panel', 'shape', env.rectangle( 0, bodyY, width, balloonH, 6 * S, color ))
			env.set( 'panel', 'tip', string.format(
				'%.2f, %.2f | LineTo %.2f, %.2f | LineTo %.2f, %.2f | ClosePath 1',
				tipX - tip, base, tipX, point, tipX + tip, base
			))
			env.set( 'panel', 'shape2', 'Path tip | Fill Color ' .. color .. ' | StrokeWidth 0' )
			env.show( 'panel', true )
			env.text( 'header', text, balloonX, balloonY, alpha, '255,255,255', 180 * S )
		end,


		--- One beam from the tile to each icon.
		-- @tparam table positions Current center of each icon.
		-- @tparam number alpha Fade of the stack.
		beams = function( positions, alpha )
			for index = 1, page do
				local shape = 'shape' .. ( index == 1 and '' or index )
				local at = positions[ index ]
				local dx, dy = at.x - pivotX, at.y - edgeY
				local length = math.max( 1, math.sqrt( dx * dx + dy * dy ))
				-- Perpendicular to the beam, half an icon wide at its end
				local px, py = -dy / length * ICON * 0.46, dx / length * ICON * 0.46

				env.set( 'beams', 'beam' .. index, string.format(
					'%.2f, %.2f | LineTo %.2f, %.2f | LineTo %.2f, %.2f | ClosePath 1',
					env.left( pivotX ), env.top( edgeY ),
					env.left( at.x + px ), env.top( at.y + py ),
					env.left( at.x - px ), env.top( at.y - py )
				))
				env.set( 'beams', shape, 'Path beam' .. index .. ' | Fill Color '
					.. cor.fade( '255,255,255', alpha, 26 ) .. ' | StrokeWidth 0' )
			end

			env.show( 'beams', page > 0 )
		end
	}
end
