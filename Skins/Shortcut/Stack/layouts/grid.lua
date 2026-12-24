
--- Grid of the Stack skin, as in macOS: title, 3 x 3 items, a tip pointing to
-- the tile and a footer with page buttons, counter and settings.
--
-- @module layouts.grid
-- @author F4Jonatas
-- @license GPL v2.0 License

local COLUMNS, ROWS = 3, 3
local BACKGROUND = { 42, 42, 46, 238 }



--- Places of the grid.
-- @tparam table env Tile, screen and drawing helpers of the panel script.
-- @treturn table Layout of the style.
return function( env )
	local S, tile, area = env.scale, env.tile, env.area
	local cellW, cellH = 72 * S, 68 * S
	local pad, head, foot = 10 * S, 24 * S, 24 * S
	local radius, tip, gap = 12 * S, 9 * S, 11 * S

	local page = math.min( env.total, COLUMNS * ROWS )
	local rows = math.max( 1, math.ceil( page / COLUMNS ))
	local w = COLUMNS * cellW + 2 * pad
	local h = head + rows * cellH + foot + 2 * pad
	local x = env.clamp( tile.x + tile.w / 2 - w / 2, area.left + env.edge, area.right - w - env.edge )
	local y = env.up and tile.y - gap - h or tile.y + tile.h + gap
	y = env.clamp( y, area.top + env.edge, area.bottom - h - env.edge )

	-- The tip follows the tile even when the screen edge pushes the panel
	local tipX = env.clamp( tile.x + tile.w / 2, x + radius + tip, x + w - radius - tip )
	local footY = y + h - pad - foot / 2

	local places = {}

	for index = 1, page do
		local cellX = x + pad + (( index - 1 ) % COLUMNS ) * cellW
		local cellY = y + pad + head + math.floor(( index - 1 ) / COLUMNS ) * cellH

		places[ index ] = {
			icon  = { x = cellX + cellW / 2, y = cellY + 4 * S + env.icon / 2, angle = 0 },
			label = {
				x = cellX + cellW / 2, y = cellY + 7 * S + env.icon,
				w = cellW - 6 * S, h = 26 * S, clip = 2,
				align = 'CenterTop', color = '215,215,220', angle = 0
			},
			cell  = {
				x = cellX + cellW / 2, y = cellY + cellH / 2,
				w = cellW - 4 * S, h = cellH - 2 * S, radius = 7 * S, angle = 0,
				idle = { 0, 0, 0, 1 }, over = '255,255,255,30'
			}
		}
	end


	--- A page button: a circle with a chevron.
	local function button( name, centerX, direction, enabled, alpha )
		local r = 7.5 * S
		local color = '255,255,255,' .. math.floor(( enabled and 190 or 55 ) * alpha )

		env.set( name, 'x', env.left( centerX - r ))
		env.set( name, 'y', env.top( footY - r ))
		env.set( name, 'shape', string.format(
			'Ellipse %.2f, %.2f, %.2f | Fill Color 0,0,0,1 | StrokeWidth %.2f | Stroke Color %s',
			r, r, r - S, 1.1 * S, color
		))
		env.set( name, 'chevron', string.format(
			'%.2f, %.2f | LineTo %.2f, %.2f | LineTo %.2f, %.2f',
			r - direction * 1.5 * S, r - 3 * S,
			r + direction * 1.8 * S, r,
			r - direction * 1.5 * S, r + 3 * S
		))
		env.set( name, 'shape2', 'Path chevron | Fill Color 0,0,0,0 | StrokeWidth ' .. 1.1 * S .. ' | Stroke Color ' .. color )
		env.show( name, true )
	end


	return {
		page   = page,
		step   = math.max( 1, page ),
		paged  = true,
		start  = { x = tile.x + tile.w / 2, y = tile.y + tile.h / 2 },
		ease   = 'outBack',
		duration = 0.28,
		stagger  = 0.018,
		bounds = {
			{ x = x, y = y, w = w, h = h },
			{ x = tipX - tip, y = env.up and y + h or y - tip, w = 2 * tip, h = tip }
		},

		places = function()
			return places
		end,


		decor = function( alpha, state )
			local color = string.format( '%d,%d,%d,%d', BACKGROUND[1], BACKGROUND[2], BACKGROUND[3], BACKGROUND[4] * alpha )
			local meterY = env.up and y or y - tip
			local bodyY  = env.up and 0 or tip
			local base   = env.up and h or tip
			local point  = env.up and h + tip or 0

			env.set( 'panel', 'x', env.left( x ))
			env.set( 'panel', 'y', env.top( meterY ))
			env.set( 'panel', 'shape', env.rectangle( 0, bodyY, w, h, radius, color ))
			env.set( 'panel', 'tip', string.format(
				'%.2f, %.2f | LineTo %.2f, %.2f | LineTo %.2f, %.2f | ClosePath 1',
				tipX - x - tip, base, tipX - x, point, tipX - x + tip, base
			))
			env.set( 'panel', 'shape2', 'Path tip | Fill Color ' .. color .. ' | StrokeWidth 0' )
			env.show( 'panel', true )

			env.text( 'header', env.title, x + w / 2, y + pad + head / 2 - 2 * S, alpha, '255,255,255' )

			local pages = math.max( 1, math.ceil( env.total / math.max( 1, page )))
			local current = math.floor( state.offset / math.max( 1, page )) + 1
			local counter = env.total == 0 and 'Empty folder'
				or string.format( '%d / %d  (%d %s)', current, pages, env.total, env.total == 1 and 'item' or 'items' )

			env.text( 'count', counter, x + w / 2, footY, alpha, '170,170,178' )
			env.text( 'gear', '⚙', x + w - pad - 8 * S, footY, alpha, '200,200,208' )
			button( 'prev', x + pad + 8 * S, -1, current > 1, alpha )
			button( 'next', x + pad + 27 * S, 1, current < pages, alpha )
		end
	}
end
