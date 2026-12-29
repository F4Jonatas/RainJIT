--- Shared runtime state of the skin.
--
-- Copyright (C) 2026 F4Jonatas
--
-- This program is free software; you can redistribute it and/or modify
-- it under the terms of the GNU General Public License as published by
-- the Free Software Foundation; either version 2 of the License, or
-- (at your option) any later version. See the header of script.lua.
--
-- SPDX-License-Identifier: GPL-2.0-or-later
--
-- Derived in part from LuminaDesk 1.2.2 (LuminaHub.lua) by Antigravity, MIT
-- License. The original notice is kept in THIRD_PARTY_NOTICES.md.
--
-- Every module reads and writes the same table, so a value has one owner
-- and one name. `require` caches it, so all modules see the same instance.
--
-- @module lumina.state

return {
	initialized = false,
	tickCount   = 0,

	-- Include file where rain:var persists the settings
	settingsFile = 'Settings.inc',

	-- Weather
	location         = 'Kuala Lumpur',
	locationDisplay  = '',
	tempUnit         = 'C',
	sunriseStr       = nil,
	sunsetStr        = nil,
	utcOffset        = nil,   -- seconds, from Open-Meteo (timezone=auto)
	isDay            = 1,
	geoFallbackUsed  = false,
	weatherToken     = 0,     -- invalidates late answers of an older weather chain

	-- Currency (Yahoo Finance live forex + fawazahmed0 fallback)
	currRefreshMin      = 5,
	currNeedsFallback   = {},
	currFallbackRates   = nil,
	currFallbackPending = false,
	currToken           = {},
	pairRaw             = {}, -- [idx] = { base, quote } after an input, nil = read the variables

	-- RSS
	activeFeed           = 2,
	feedSiteUrl          = '',
	articleUrls          = {},
	rssRotateMin         = 15,
	lastNonZeroRotateMin = 15,
	rssRotateTicks       = 0,
	rssLoading           = false,
	rssLoadingTicks      = 0,
	rssToken             = 0,

	-- Appearance
	backdropStyle = 'Glass',
	skinSize      = 'Normal',
	scale         = 1.0
}