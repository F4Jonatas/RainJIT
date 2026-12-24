
--- Styles of the stack and the menu that chooses one.
-- Shared by the tile and the panel of the Stack skin.
--
-- @module stylemenu
-- @author F4Jonatas
-- @license GPL v2.0 License

local popupmenu = require( 'menu.popupmenu' )


local M = {}


--- Styles in the order of the menu. Each `value` is a module of `Stack/layouts`.
M.list = {
	{ value = 'grid', name = 'Grid' },
	{ value = 'fan',  name = 'Fan'  },
	{ value = 'arc',  name = 'Arc'  }
}



--- Style to use for a saved value.
-- @tparam string|nil saved Value of the depot.
-- @treturn string A `value` of `M.list`; `grid` when unknown.
--
-- @usage local style = stylemenu.value( dp:get( 'view' ))
function M.value( saved )
	-- The fan replaced the column
	if saved == 'column' then
		return 'fan'
	end

	for _, style in ipairs( M.list ) do
		if style.value == saved then
			return saved
		end
	end

	return 'grid'
end



--- Menu with the styles, the current one marked.
-- @tparam string current Style in use.
-- @tparam function pick Called with the `value` of the chosen style.
-- @return (table) Menu of `menu.popupmenu`
--
-- @usage popupmenu( rain.hwnd ):sub( stylemenu.build( 'grid', save ), 'Stack Style' ):show()
function M.build( current, pick )
	local menu = popupmenu()

	for _, style in ipairs( M.list ) do
		menu:add(
			style.name .. '\t\t' .. ( current == style.value and '◉' or '○' ),
			function() pick( style.value ) end
		)
	end

	return menu
end



return M
