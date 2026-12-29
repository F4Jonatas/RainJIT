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
FFTSize=2048
FFTOverlap=1536
; Bands of the style in use, and the number each style keeps
Bands=24
BandsClassic=24
BandsDynamic=24
BandsCharts=40
; Band count the Idx values of the lobes refer to
LobeBands=24
Sensitivity=20
FFTAttack=10
FFTDecay=425

; Frequency range of the log-spaced bands (not adjustable in the panel)
FreqMin=40
FreqMax=14000

; Animation: Classic, Dynamic or Charts
Style=Dynamic

; Character of the Charts columns, as its code point (live)
Char=0x26AB

; Lobe shape (live)
LobeW=30
CoreRatio=0.85

; 1 = the lobes follow the loudest recent level, whatever the volume
AutoGain=1

; Per-lobe values (live). Lobe 1 is at the screen edge, lobe 5 next to the center.
Idx1=5
Idx2=7
Idx3=8
Idx4=10
Idx5=22
Gain1=1.3
Gain2=1.6
Gain3=1.6
Gain4=1.9
Gain5=1.8
Max1=35
Max2=40
Max3=30
Max4=25
Max5=18
