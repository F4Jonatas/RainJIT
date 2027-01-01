; SPDX-License-Identifier: GPL-2.0-only
;
; RainJIT-AudioWave
; Copyright (C) 2026 F4Jonatas
;
; This program is free software; you can redistribute it and/or modify
; it under the terms of the GNU General Public License as published by
; the Free Software Foundation; version 2 of the License.
;
; This program is distributed in the hope that it will be useful,
; but WITHOUT ANY WARRANTY; without even the implied warranty of
; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
; GNU General Public License for more details.
;
; You should have received a copy of the GNU General Public License
; along with this program; if not, see
; <https://www.gnu.org/licenses/old-licenses/gpl-2.0.html>.


; Shared settings. The controls skin rewrites these values with
; !WriteKeyValue, and the main skin reads them through @Include.
; Defaults are also stored in Controls.lua (Reset button).

[variables]
	; Audio analysis (changing these reloads the main skin)
	FFTSIZE      = 2048
	FFTOVERLAP   = 1536
	; Bands of the style in use, and the number each style keeps
	BANDS        = 24
	BANDSCLASSIC = 24
	BANDSDYNAMIC = 24
	BANDSCHARTS  = 40
	; Band count the Idx values of the lobes refer to
	LOBEBANDS    = 24
	SENSITIVITY  = 20
	FFTATTACK    = 10
	FFTDECAY     = 425

	; Frequency range of the log-spaced bands (not adjustable in the panel)
	FREQMIN      = 40
	FREQMAX      = 14000

	; Animation: Classic, Dynamic or Charts
	STYLE        = Dynamic

	; Character of the Charts columns, as its code point (live)
	CHAR         = 0x26AB

	; Lobe shape (live)
	LOBEW        = 30
	CORERATIO    = 0.85

	; 1 = the lobes follow the loudest recent level, whatever the volume
	AUTOGAIN     = 1

	; Per-lobe values (live). Lobe 1 is at the screen edge, lobe 5 next to the center.
	IDX1         = 5
	IDX2         = 7
	IDX3         = 8
	IDX4         = 10
	IDX5         = 22
	GAIN1        = 1.3
	GAIN2        = 1.6
	GAIN3        = 1.6
	GAIN4        = 1.9
	GAIN5        = 1.8
	MAX1         = 35
	MAX2         = 40
	MAX3         = 30
	MAX4         = 25
	MAX5         = 18
