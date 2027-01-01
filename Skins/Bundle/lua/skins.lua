--- Skins of Rainmeter: the folders of the skins folder with `.ini` files, their
-- metadata and whether Rainmeter has them loaded. Nothing is written.
--
-- The folders are read on other threads by `lfs.list`, and the INI files in
-- short slices of the main thread, so Rainmeter keeps answering.
--
-- @module skins
-- @author F4Jonatas
-- @license GPL v2.0 License
--
-- @usage
-- local skins = require( 'skins' )
--
-- skins.scan( function( list, err )
--     for _, skin in ipairs( list or {}) do
--         print( skin.config, skin.active )
--     end
-- end )

local lfs   = require( 'lfs' )
local ini   = require( 'ini' )
local timer = require( 'timer' )

local skins = {}

-- Keys read from the [Metadata] section.
local METADATA = { 'name', 'author', 'version', 'license', 'information' }

-- Links inside links that are followed. It ends a link that points above itself.
local MAX_LINKS = 4

-- Seconds spent on INI files before Rainmeter gets the thread back, and the
-- milliseconds until the next slice.
local SLICE = 0.01
local PAUSE = 15



--- Compares names the way NTFS orders them, which is the order Rainmeter uses
-- to number the files of a folder.
-- @param (string) a
-- @param (string) b
-- @return (boolean) `true` when `a` comes first.
local function byName( a, b )
	return a:upper() < b:upper()
end



--- Picks the file whose metadata describes a config: the loaded one, then
-- `skin.ini`, then the first.
-- @param (table) files - File names.
-- @param (number) active - Position of the loaded file, `0` when none.
-- @return (string) File name.
local function mainFile( files, active )
	if files[ active ] then
		return files[ active ]
	end

	for _, file in ipairs( files ) do
		if file:lower() == 'skin.ini' then
			return file
		end
	end

	return files[1]
end



--- Finds the `.ini` files of every config. Names starting with `@` or `.` are
-- not part of the skins. `lfs.list` does not enter links, so each link gets a
-- listing of its own.
-- @param (string) root - Skins folder, without the trailing `\`.
-- @param (function) done - `done( found )`, with the file names by config, or
-- `done( nil, message )`.
local function find( root, done )
	local found, pending = {}, 0

	local function finish()
		pending = pending - 1

		if pending == 0 then
			done( found )
		end
	end

	local function list( folder, subfolders, links )
		-- Folders with nothing listed inside: empty ones and links.
		local childless = {}

		pending = pending + 1

		local job, err = lfs.list( folder, { subfolders = subfolders, hidden = true }, function( items, last )
			for _, item in ipairs( items ) do
				if not item.filePath:sub( #root + 1 ):find( '\\[@.]' ) then
					childless[ item.path ] = nil

					if item.directory then
						if subfolders then
							childless[ item.filePath ] = true
						else
							list( item.filePath, true, links )
						end

					elseif item.file:lower():match( '%.ini$' ) then
						-- Files directly in the skins folder are not skins.
						local config = item.path:sub( #root + 2 )

						if config ~= '' then
							found[ config ] = found[ config ] or {}
							table.insert( found[ config ], item.file )
						end
					end
				end
			end

			if not last then
				return
			end

			for path in pairs( childless ) do
				if links < MAX_LINKS and lfs.symlinkattributes( path, 'mode' ) == 'link' then
					list( path, true, links + 1 )
				end
			end

			finish()
		end )

		if not job then
			if folder == root then
				done( nil, err )
			else
				finish()
			end
		end
	end

	list( root, false, 0 )
end



--- Reads what is shown about a config.
-- @param (table) base - `root` (the skins folder) and `settings` (path of
-- `Rainmeter.ini`).
-- @param (string) config - Folder inside the root.
-- @param (table) files - Its `.ini` files.
-- @return (table) Entry of the list.
local function describe( base, config, files )
	table.sort( files, byName )

	local active   = tonumber( ini.get( base.settings, config, 'Active' )) or 0
	local path     = base.root ..'\\'.. config ..'\\'.. mainFile( files, active )
	local metadata = ini.section( path, 'Metadata' )

	local skin = {
		config = config,
		files  = files,
		active = active,
	}

	for _, key in ipairs( METADATA ) do
		skin[ key ] = metadata[ key ]
	end

	return skin
end



--- Lists the configs of every skin.
-- @param (function) done - `done( list )`, or `done( nil, message )`. The list
-- is sorted by config, and each entry has `config`, `files`, `active` (position
-- of the loaded file in `files`, `0` when not loaded) and, when the skin
-- declares them, `name`, `author`, `version`, `license` and `information`.
function skins.scan( done )
	local base = {
		root     = rain:var( 'SKINSPATH' ):gsub( '[\\/]+$', '' ),
		settings = rain:var( 'SETTINGSPATH' ) ..'Rainmeter.ini',
	}

	find( base.root, function( found, err )
		if not found then
			return done( nil, err )
		end

		local configs = {}

		for config in pairs( found ) do
			configs[ #configs + 1 ] = config
		end

		table.sort( configs, byName )

		local list, position = {}, 0

		timer.every( PAUSE, function()
			local stop = os.clock() + SLICE

			repeat
				position = position + 1

				local config = configs[ position ]

				if not config then
					done( list )
					return false
				end

				list[ #list + 1 ] = describe( base, config, found[ config ])
			until os.clock() >= stop
		end ):play()
	end )
end



return skins
