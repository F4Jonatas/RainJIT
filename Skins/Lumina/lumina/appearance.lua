--- Backdrop style and skin size switchers.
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
-- @module lumina.appearance

local meter  = require( 'meter' )
local paleta = require( 'paleta' )
local S      = require( 'lumina.state' )

local SIZE_ORDER = {
	'Small',
	'Normal',
	'Medium',
	'Large'
}

local SIZE_SCALES = {
	['Small' ] = 0.80,
	['Normal'] = 1.00,
	['Medium'] = 1.20,
	['Large' ] = 1.45
}


local function ApplyBackdrop()
	local style = rain:var( 'BackdropStyle' ) or 'Glass'
	S.backdropStyle = style
	local s = S.scale or 1.0

	local background = meter( 'background' )
	local themebtn   = meter( 'MeterThemeBtn' )

	if style == 'WarmGlass' then
		background:fill( 34,25,18,168 )
		themebtn:text( 'Warm' )

	elseif style == 'Chameleon' then
		local image, err = paleta.load( paleta.wallpaper() )
		if not image then
			return background:fill( 'transparent' )
		end
		local theme = image:extract()
		background:fill( table.concat( theme.Background1, ',' ) .. ',170' )
		themebtn:text( 'Chameleon' )

	else
		S.backdropStyle = 'Glass'
		background:fill( 15,18,26,178 )
		themebtn:text( 'Glass' )

	end

	background:update()
	themebtn:update()
	rain:bang( 'redraw' )
end


--- Cycles Glass -> WarmGlass -> Clear -> Glass.
local function CycleBackdrop()
	local nextStyle = 'WarmGlass'
	if S.backdropStyle == 'WarmGlass' then
		nextStyle = 'Chameleon'

	elseif S.backdropStyle == 'Chameleon' then
		nextStyle = 'Glass'
	end

	-- In memory (read by ApplyBackdrop) and on disk
	rain:var( 'BackdropStyle', nextStyle )
	rain:var( 'BackdropStyle', nextStyle, S.settingsFile )
	ApplyBackdrop()
end


-- @param (string) [sizeName="Normal"] - Size Name
local function NormalizeSkinSize( sizeName )
	local low = string.trim( tostring( sizeName or 'Normal' )):lower()

	if low == 'small' or low == 's' then
		return 'Small'

	elseif low == 'medium' or low == 'm' then
		return 'Medium'

	elseif low == 'large' or low == 'l' then
		return 'Large'

	else
		return 'Normal'
	end
end


local function UpdateSizeButton()
	meter( 'MeterSizeBtn' ):text( S.skinSize ):update()
end


--- Applies a skin size, saves it and refreshes the skin.
-- @param (string) sizeName - Small, Normal, Medium or Large
local function SetSkinSize( sizeName )
	local target   = NormalizeSkinSize( sizeName )
	local scaleVal = SIZE_SCALES[ target ] or 1.00

	S.skinSize = target
	S.scale    = scaleVal

	-- Only on disk: the refresh reads the file again
	rain:var( 'SkinSize', target, S.settingsFile )
	rain:var( 'Scale', string.format( '%.2f', scaleVal ), S.settingsFile )
	rain:bang( 'refresh' )
end


local function CycleSkinSize()
	local nextSize = 'Normal'

	for i = 1, #SIZE_ORDER do
		if SIZE_ORDER[ i ] == S.skinSize then
			nextSize = SIZE_ORDER[( i % #SIZE_ORDER ) + 1 ]
			break
		end
	end

	SetSkinSize( nextSize )
end

return {
	ApplyBackdrop = ApplyBackdrop,
	CycleBackdrop = CycleBackdrop,
	SetSkinSize = SetSkinSize,
	CycleSkinSize = CycleSkinSize,
	UpdateSizeButton = UpdateSizeButton,
	NormalizeSkinSize = NormalizeSkinSize,
	SIZE_SCALES = SIZE_SCALES
}
