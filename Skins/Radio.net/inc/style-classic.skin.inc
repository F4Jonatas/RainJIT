; Classic waves: outer and core, one color per position.
; Loaded by waves-skin.ini, chosen in the controls panel.
;
; @author F4Jonatas
; @license GPL v2.0 License


[body]
	meter         = shape
	shape         = rectangle 0, 0, #WIDTH#, #HEIGHT#, #RADIUS# | fill color ffffff00 | strokeWidth 0
	w             = #WIDTH#
	h             = #HEIGHT#
	shape2        = line 5, #CENTER_Y#, ( #WIDTH# - 5 ), #CENTER_Y# | strokeWidth 5 | strokeColor 255,255,255,40
	; Lobe 1 (pink, cream core)
	shape3        = path lobe1LOuter | strokeWidth 0 | fill color 255,0,55,255
	shape4        = path lobe1LCore  | strokeWidth 0 | fill color 255,252,225,255
	shape5        = path lobe1ROuter | strokeWidth 0 | fill color 255,0,55,255
	shape6        = path lobe1RCore  | strokeWidth 0 | fill color 255,252,225,255
	; Lobe 2 (pink, cream core)
	shape7        = path lobe2LOuter | strokeWidth 0 | fill color 255,0,150,255
	shape8        = path lobe2LCore  | strokeWidth 0 | fill color 255,252,225,255
	shape9        = path lobe2ROuter | strokeWidth 0 | fill color 255,0,150,255
	shape10       = path lobe2RCore  | strokeWidth 0 | fill color 255,252,225,255
	; Lobe 3 (purple, cream core)
	shape11       = path lobe3LOuter | strokeWidth 0 | fill color 170,40,255,255
	shape12       = path lobe3LCore  | strokeWidth 0 | fill color 255,252,225,255
	shape13       = path lobe3ROuter | strokeWidth 0 | fill color 170,40,255,255
	shape14       = path lobe3RCore  | strokeWidth 0 | fill color 255,252,225,255
	; Lobe 4 (blue, cream core)
	shape15       = path lobe4LOuter | strokeWidth 0 | fill color 0,90,255,255
	shape16       = path lobe4LCore  | strokeWidth 0 | fill color 255,252,225,255
	shape17       = path lobe4ROuter | strokeWidth 0 | fill color 0,90,255,255
	shape18       = path lobe4RCore  | strokeWidth 0 | fill color 255,252,225,255
	; Lobe 5 (cyan, cream core, next to the center)
	shape19       = path lobe5LOuter | strokeWidth 0 | fill color 0,217,255,255
	shape20       = path lobe5LCore  | strokeWidth 0 | fill color 255,252,225,255
	shape21       = path lobe5ROuter | strokeWidth 0 | fill color 0,217,255,255
	shape22       = path lobe5RCore  | strokeWidth 0 | fill color 255,252,225,255
	; Center line (on top)
	shape23       = line 5, #CENTER_Y#, ( #WIDTH# - 5 ), #CENTER_Y#, #CENTER_Y# | strokeWidth 2 | strokeColor 255,255,255,255
	; Fake Paths
	lobe1LOuter   = 0,0 | lineTo 0,0,0,0
	lobe1LCore    = 0,0 | lineTo 0,0,0,0
	lobe1ROuter   = 0,0 | lineTo 0,0,0,0
	lobe1RCore    = 0,0 | lineTo 0,0,0,0
	lobe2LOuter   = 0,0 | lineTo 0,0,0,0
	lobe2LCore    = 0,0 | lineTo 0,0,0,0
	lobe2ROuter   = 0,0 | lineTo 0,0,0,0
	lobe2RCore    = 0,0 | lineTo 0,0,0,0
	lobe3LOuter   = 0,0 | lineTo 0,0,0,0
	lobe3LCore    = 0,0 | lineTo 0,0,0,0
	lobe3ROuter   = 0,0 | lineTo 0,0,0,0
	lobe3RCore    = 0,0 | lineTo 0,0,0,0
	lobe4LOuter   = 0,0 | lineTo 0,0,0,0
	lobe4LCore    = 0,0 | lineTo 0,0,0,0
	lobe4ROuter   = 0,0 | lineTo 0,0,0,0
	lobe4RCore    = 0,0 | lineTo 0,0,0,0
	lobe5LOuter   = 0,0 | lineTo 0,0,0,0
	lobe5LCore    = 0,0 | lineTo 0,0,0,0
	lobe5ROuter   = 0,0 | lineTo 0,0,0,0
	lobe5RCore    = 0,0 | lineTo 0,0,0,0
	updateDivider = -1
