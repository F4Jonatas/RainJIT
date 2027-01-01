--- Values the skins of this root config saved in the depot. Nothing is written.
--
-- The depot lists the names of one skin and group at a time, so the skins come
-- from the folders and the groups from `GROUPS`. Values of a folder that no
-- longer exists, or of a group that is not listed, are not found.
--
-- @module datasets
-- @author F4Jonatas
-- @license GPL v2.0 License
--
-- @usage
-- local datasets = require( 'datasets' )
-- local skins    = require( 'skins' )
--
-- skins.scan( function( list )
--     for _, set in ipairs( datasets.list( list )) do
--         print( set.skin, set.group, #set.values )
--     end
-- end )

local depot = require( 'depot' )

local datasets = {}

-- Groups used by the skins, by skin folder.
local GROUPS = {
	Wallpaper = { 'wallhaven', 'uhdpaper' },
}



--- Adds the values of one skin and group to `list`, when there are any.
-- @param (table) list - Receives the set.
-- @param (string) title - Skin shown to the user.
-- @param (string) skin - Skin of the depot.
-- @param (string) [group] - Group of the depot.
local function add( list, title, skin, group )
	local store  = depot{ skin = skin, group = group }
	local values = {}

	for _, name in ipairs( store:keys()) do
		values[ #values + 1 ] = {
			name  = name:lower(), -- the depot keeps names in upper case
			value = store:get( name, '', true ),
			type  = type( store:get( name )), -- as saved: string, number or boolean
		}
	end

	if #values > 0 then
		list[ #list + 1 ] = { skin = title, group = group, values = values }
	end
end



--- Lists the saved values.
-- @param (table) skins - Result of `skins.scan()`. Only the ones of this root
-- config are read: the depot belongs to it.
-- @return (table) Array of sets. Each one has `skin`, `group` (when it has
-- one) and `values`, an array of `name`, `value` (as a string) and `type` (how
-- it was saved), in the order they were created.
function datasets.list( skins )
	local list   = {}
	local root   = tostring( rain:var( 'ROOTCONFIG' ))
	local prefix = ( root ..'\\' ):lower()

	-- `..` from a skin of the first level is the root config itself, which an
	-- empty name cannot reach.
	add( list, root, '..' )

	for _, item in ipairs( skins ) do
		-- The config of the root does not match: it was read above.
		if item.config:sub( 1, #prefix ):lower() == prefix then
			local folder = item.config:sub( #prefix + 1 )

			add( list, folder, folder )

			for _, group in ipairs( GROUPS[ folder ] or {}) do
				add( list, folder, folder, group )
			end
		end
	end

	return list
end



return datasets
