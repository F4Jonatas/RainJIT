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
-- Layout (modules live in the `lumina` folder, next to this file):
--
--   script.lua            entry point: skin API for the .ini + lifecycle
--   lumina/state.lua      shared runtime state
--   lumina/http.lua       transport (fetch.async), JSON and failure helpers
--   lumina/weather.lua    weather, forecast, geocoding, daylight arc
--   lumina/currency.lua   forex pairs
--   lumina/feeds.lua      RSS / Atom reader
--   lumina/appearance.lua backdrop and skin size
--
-- @script script.lua


local glass  = require( 'glass'  )
local depot  = require( 'depot'  )
local meter  = require( 'meter'  )

require( 'string.utils' )

local S          = require( 'lumina.state' )
local weather    = require( 'lumina.weather' )
local currency   = require( 'lumina.currency' )
local feeds      = require( 'lumina.feeds' )
local appearance = require( 'lumina.appearance' )

local dp = depot()

if dp:get( 'glass', true ) then
	glass( rain.hwnd, { effect = 'acrylic', corners = 'round' })
end


-- SKIN API
-- Globals called from the .ini through !CommandMeasure lua "..."

-- Weather
OnLocationInput       = weather.OnLocationInput
ToggleTempUnit        = weather.ToggleTempUnit

-- Currency
OnPairInput           = currency.OnPairInput

-- Feeds
SelectFeed            = feeds.SelectFeed
PrevFeed              = feeds.PrevFeed
NextFeed              = feeds.NextFeed
OpenArticle           = feeds.OpenArticle
OpenFeedSite          = feeds.OpenFeedSite
ToggleRSSRotate       = feeds.ToggleRSSRotate
OnRotateIntervalInput = feeds.OnRotateIntervalInput

-- Appearance
ApplyBackdrop         = appearance.ApplyBackdrop
CycleBackdrop         = appearance.CycleBackdrop
SetSkinSize           = appearance.SetSkinSize
CycleSkinSize         = appearance.CycleSkinSize



--- Reloads weather, currency and the active feed.
function RefreshAll()
	weather.FetchWeather()
	currency.FetchCurrency()
	feeds.SelectFeed( S.activeFeed )
end



-- =====================================================================
--  LIFECYCLE & REFRESH SCHEDULER
-- =====================================================================

function rain:init()
	S.activeFeed = math.floor( tonumber( rain:var( 'ActiveFeed' )) or 2 )
	if S.activeFeed < 1 or S.activeFeed > 7 then
		S.activeFeed = 2
	end

	S.location      = tostring( rain:var( 'Location' ) or 'Kuala Lumpur' )
	S.tempUnit      = ( tostring( rain:var( 'TempUnit' )):upper() == 'F' ) and 'F' or 'C'
	S.backdropStyle = rain:var( 'BackdropStyle' ) or 'Glass'
	S.skinSize      = appearance.NormalizeSkinSize( rain:var( 'SkinSize' ))
	S.pairRaw       = {}

	local expectedScale = appearance.SIZE_SCALES[ S.skinSize ] or 1.00
	local currentScale  = tonumber( rain:var( 'Scale' )) or 1.00

	S.scale = currentScale
	if math.abs( currentScale - expectedScale ) > 0.005 then
		S.scale = expectedScale
		rain:var( 'Scale', string.format( '%.2f', expectedScale ), S.settingsFile )
		rain:bang( 'refresh' )
		return
	end

	S.rssRotateMin = math.max( 0, math.floor( tonumber( rain:var( 'RSSRotateMinutes' )) or 15 ))
	if S.rssRotateMin > 0 then
		S.lastNonZeroRotateMin = S.rssRotateMin
	end

	S.currRefreshMin = math.max( 1, math.floor( tonumber( rain:var( 'CurrencyRefreshMinutes' )) or 5 ))
end



--- Called every frame
-- @param (number) au - accumulated updates (resets every ~9 quadrillion seconds)
-- @param (number) dt - delta time in seconds (clamped to 0.0-1.0)
function rain:update( au, dt )
	if not S.initialized then
		S.initialized = true
		appearance.ApplyBackdrop()
		appearance.UpdateSizeButton()
		feeds.UpdateRotateButton()
		RefreshAll()
	end

	-- Skin Update=5000 (every 5 seconds -> 12 ticks per minute):
	--   24 ticks  = 2 minutes             -> refresh Sun Arc position
	--  180 ticks  = 15 minutes            -> refresh Weather (and current RSS if auto-rotate is off)
	--   N*12 ticks = CurrencyRefreshMin   -> refresh live Yahoo forex currency rates
	--   R*12 ticks = RSSRotateMinutes     -> auto-rotate to next RSS feed
	S.tickCount = S.tickCount + 1

	-- Safety timeout so "Updating..." can never stay stuck if a feed hangs
	if S.rssLoading then
		S.rssLoadingTicks = S.rssLoadingTicks + 1
		if S.rssLoadingTicks >= 5 then -- 25 seconds
			S.rssLoading = false
			meter( 'MeterFeedStatus' )
				:text( string.format( '%d/7 #SymBullet# Timeout', S.activeFeed ))
				:update()
			rain:bang( 'redraw' )
		end
	end

	if S.tickCount % 24 == 0 then
		weather.UpdateSunArc( nil )
		rain:bang( 'redraw' )
	end

	if S.tickCount % ( S.currRefreshMin * 12 ) == 0 then
		currency.FetchCurrency()
	end

	if S.tickCount % 180 == 0 then
		weather.FetchWeather()
		if S.rssRotateMin == 0 then
			feeds.SelectFeed( S.activeFeed )
		end
	end

	if S.rssRotateMin > 0 then
		S.rssRotateTicks = S.rssRotateTicks + 1
		if S.rssRotateTicks >= ( S.rssRotateMin * 12 ) then
			S.rssRotateTicks = 0
			feeds.RotateNextConfiguredFeed()
		end
	end

	return 0
end
