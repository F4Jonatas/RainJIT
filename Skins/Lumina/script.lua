--- LuminaDesk - RainJIT port (entry point).
--
-- Copyright (C) 2026 F4Jonatas
--
-- This program is free software; you can redistribute it and/or modify
-- it under the terms of the GNU General Public License as published by
-- the Free Software Foundation; either version 2 of the License, or
-- (at your option) any later version.
--
-- This program is distributed in the hope that it will be useful,
-- but WITHOUT ANY WARRANTY; without even the implied warranty of
-- MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
-- GNU General Public License for more details.
--
-- You should have received a copy of the GNU General Public License along
-- with this program; if not, write to the Free Software Foundation, Inc.,
-- 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
--
-- SPDX-License-Identifier: GPL-2.0-or-later
--
-- Derived from LuminaDesk 1.2.2 (LuminaHub.lua) by Antigravity, which is
-- distributed under the MIT License. The original MIT copyright and
-- permission notice must be kept with this work: see THIRD_PARTY_NOTICES.md.
--
-- Layout (modules live in the `lua` folder, meters and settings in `inc`):
--
--   script.lua          entry point: skin API for the .ini and timers
--   lua/ui.lua          colors, saved settings and buttons
--   lua/tips.lua        tooltips
--   lua/http.lua        transport (fetch.async), JSON and failure helpers
--   lua/weather.lua     weather, forecast, geocoding, daylight arc
--   lua/currency.lua    forex pairs
--   lua/feeds.lua       RSS / Atom reader
--   lua/appearance.lua  backdrop and zoom
--
-- @script script.lua


local depot = require( 'depot' )
local glass = require( 'glass' )
local timer = require( 'timer' )
local meter = require( 'meter' )
local utf8  = require( 'string.utf8' )

require( 'string.utils' )

local ui         = require( 'ui'         )
local weather    = require( 'weather'    )
local currency   = require( 'currency'   )
local feeds      = require( 'feeds'      )
local appearance = require( 'appearance' )

local dp = depot{ skin = 'Lumina' }

-- minutes between two weather requests and two moves of the sun
local WEATHER_MINUTES = 15
local SUN_MINUTES     = 2

-- glyphs of Segoe Fluent Icons, by meter
local GLYPHS = {
	pin          = 0xE707,
	iconSize     = 0xE8A3,
	iconTheme    = 0xE790,
	iconRefresh  = 0xE72C,
	iconSettings = 0xE713,
	iconPrev     = 0xE76B,
	iconNext     = 0xE76C
}


local function ApplyGlass( enabled )
	if enabled then
		glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })
	else
		-- without options every effect of the window is removed
		glass( rain.hwnd )
	end
end


local function Refresh()
	weather.fetch()
	currency.fetch()
	feeds.fetch()
end



-- Globals called from the .ini through !CommandMeasure lua "..."
OnLocationInput       = weather.onLocationInput
AskLocation           = weather.askLocation
ToggleTempUnit        = weather.toggleTempUnit
OnPairInput           = currency.onPairInput
OnRotateIntervalInput = feeds.onRotateInput
AskRotate             = feeds.askRotate
CycleBackdrop         = appearance.cycleBackdrop
RefreshAll            = Refresh


--- Turn the glass effect on or off and save the choice.
function ToggleGlass()
	local enabled = not dp:get( 'glass', true )
	local ok, reason = dp:set( 'glass', enabled )

	if not ok then
		print.warn( '[LuminaDesk] the "glass" option was not saved: ' .. tostring( reason ))
	end

	ApplyGlass( enabled )
end



function rain:init()
	if dp:get( 'glass', true ) then
		ApplyGlass( true )
	end

	for name, code in pairs( GLYPHS ) do
		meter( name ):text( utf8.char( code )):update()
	end

	appearance.init()
	weather.init()
	currency.init()
	feeds.init()

	ui.button( 'btnRefresh', Refresh )
	ui.button( 'btnSettings',
		function()
			rain:bang( '["' .. rain:absPath( '#CURRENTPATH#' ) .. '"]' )
		end,
		function()
			return 'Open the skin folder'
		end
	)

	ui.commit( 'header' )
	Refresh()

	-- minutes between refreshes do not need a high resolution timer
	timer.precision = 'system'
	timer.every( SUN_MINUTES * 60000, weather.updateSunArc ):play()

	timer.every( WEATHER_MINUTES * 60000, function()
		weather.fetch()

		-- a feed that does not rotate is read again here
		if not feeds.rotating() then
			feeds.fetch()
		end
	end ):play()

	local minutes = math.max( 1, math.floor( tonumber( rain:var( 'CurrencyRefreshMinutes' )) or 5 ))
	timer.every( minutes * 60000, currency.fetch ):play()
end
