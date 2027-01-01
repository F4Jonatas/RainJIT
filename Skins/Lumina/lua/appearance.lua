--- Backdrop style and zoom switchers.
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
-- @module appearance

local meter  = require( 'meter'  )
local paleta = require( 'paleta' )
local cor    = require( 'cor'    )
local ui     = require( 'ui'     )

-- zoom factors of the size button, the same ones as in the context menu
local ZOOMS = { 0.8, 1, 1.2, 1.45 }

local STYLES = { 'Glass', 'WarmGlass', 'Chameleon' }

local WARM = '34,25,18,168'
-- the wallpaper color is darkened until the white text reads well over it
local CONTRAST = 7
-- width of the wallpaper that is read, the theme colors barely change with it
local SAMPLE_WIDTH = 256

local style = tostring( rain:var( 'BackdropStyle' ) or 'Glass' )


local function Glass()
	return tostring( rain:var( 'GLOBALS_DARK_BACKGROUND' ))
end


local function WallpaperColor()
	local path, reason = paleta.wallpaper()
	local image

	if path then
		image, reason = paleta.load( path, SAMPLE_WIDTH )
	end

	if not image then
		print.warn( '[LuminaDesk] wallpaper color: ' .. tostring( reason ))
		return nil
	end

	local color = cor.readable( image:extract().Background1, { 255, 255, 255 }, CONTRAST )
	return cor.rgb2str( color[1], color[2], color[3], 190 )
end


local function ApplyBackdrop()
	local color

	if style == 'WarmGlass' then
		color = WARM

	elseif style == 'Chameleon' then
		color = WallpaperColor() or Glass()

	else
		style = 'Glass'
		color = Glass()
	end

	local background = meter( 'background' )
	background:fill( color )
	ui.touch( background )
end


local function NextStyle()
	for i, name in ipairs( STYLES ) do
		if name == style then
			return STYLES[( i % #STYLES ) + 1 ]
		end
	end

	return STYLES[1]
end


--- Cycles Glass -> WarmGlass -> Chameleon -> Glass.
local function CycleBackdrop()
	style = NextStyle()
	ui.save( 'BackdropStyle', style )
	ApplyBackdrop()
end


-- Zoom after the current one, back to the smallest at the end of the list
local function NextZoom()
	local current = rain:zoom() or 1

	for _, zoom in ipairs( ZOOMS ) do
		if zoom > current + 0.01 then
			return zoom
		end
	end

	return ZOOMS[1]
end


local function Percent( zoom )
	return string.format( '%d%%', math.floor( zoom * 100 + 0.5 ))
end


-- Rainmeter resizes the skin and keeps the factor in its own settings
local function CycleZoom()
	rain:bang( 'setZoomFactor', tostring( NextZoom() ))
end


--- Draw the backdrop and give the size and theme buttons their actions. Call
-- it from `rain:init()`.
local function Init()
	ui.button( 'btnSize', CycleZoom, function()
		return 'Size: **' .. Percent( rain:zoom() or 1 ) .. '**\n[Click for ' .. Percent( NextZoom() ) .. ']{muted}'
	end )

	ui.button( 'btnTheme', CycleBackdrop, function()
		return 'Backdrop: **' .. style .. '**\n[Click for ' .. NextStyle() .. ']{muted}'
	end )

	ApplyBackdrop()
end


return {
	init          = Init,
	cycleBackdrop = CycleBackdrop
}
