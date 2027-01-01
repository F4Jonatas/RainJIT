; Dynamic waves: three color layers and a core.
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
	; Blue paths (fastest layer)
	shape3        = path lobe1LBlue | strokeWidth 0 | fill color 0,85,255,210
	shape4        = path lobe1RBlue | strokeWidth 0 | fill color 0,85,255,210
	shape5        = path lobe2LBlue | strokeWidth 0 | fill color 0,85,255,210
	shape6        = path lobe2RBlue | strokeWidth 0 | fill color 0,85,255,210
	shape7        = path lobe3LBlue | strokeWidth 0 | fill color 0,85,255,210
	shape8        = path lobe3RBlue | strokeWidth 0 | fill color 0,85,255,210
	shape9        = path lobe4LBlue | strokeWidth 0 | fill color 0,85,255,210
	shape10       = path lobe4RBlue | strokeWidth 0 | fill color 0,85,255,210
	shape11       = path lobe5LBlue | strokeWidth 0 | fill color 0,85,255,210
	shape12       = path lobe5RBlue | strokeWidth 0 | fill color 0,85,255,210
	; Green paths (middle layer)
	shape13       = path lobe1LGreen | strokeWidth 0 | fill color 0,255,170,190
	shape14       = path lobe1RGreen | strokeWidth 0 | fill color 0,255,170,190
	shape15       = path lobe2LGreen | strokeWidth 0 | fill color 0,255,170,190
	shape16       = path lobe2RGreen | strokeWidth 0 | fill color 0,255,170,190
	shape17       = path lobe3LGreen | strokeWidth 0 | fill color 0,255,170,190
	shape18       = path lobe3RGreen | strokeWidth 0 | fill color 0,255,170,190
	shape19       = path lobe4LGreen | strokeWidth 0 | fill color 0,255,170,190
	shape20       = path lobe4RGreen | strokeWidth 0 | fill color 0,255,170,190
	shape21       = path lobe5LGreen | strokeWidth 0 | fill color 0,255,170,190
	shape22       = path lobe5RGreen | strokeWidth 0 | fill color 0,255,170,190
	; Pink paths (slowest layer, over the others)
	shape23       = path lobe1LPink | strokeWidth 0 | fill color 255,0,136,210
	shape24       = path lobe1RPink | strokeWidth 0 | fill color 255,0,136,210
	shape25       = path lobe2LPink | strokeWidth 0 | fill color 255,0,136,210
	shape26       = path lobe2RPink | strokeWidth 0 | fill color 255,0,136,210
	shape27       = path lobe3LPink | strokeWidth 0 | fill color 255,0,136,210
	shape28       = path lobe3RPink | strokeWidth 0 | fill color 255,0,136,210
	shape29       = path lobe4LPink | strokeWidth 0 | fill color 255,0,136,210
	shape30       = path lobe4RPink | strokeWidth 0 | fill color 255,0,136,210
	shape31       = path lobe5LPink | strokeWidth 0 | fill color 255,0,136,210
	shape32       = path lobe5RPink | strokeWidth 0 | fill color 255,0,136,210
	; Core paths (cream core)
	shape33       = path lobe1LCore | strokeWidth 0 | fill color 255,252,225,255
	shape34       = path lobe1RCore | strokeWidth 0 | fill color 255,252,225,255
	shape35       = path lobe2LCore | strokeWidth 0 | fill color 255,252,225,255
	shape36       = path lobe2RCore | strokeWidth 0 | fill color 255,252,225,255
	shape37       = path lobe3LCore | strokeWidth 0 | fill color 255,252,225,255
	shape38       = path lobe3RCore | strokeWidth 0 | fill color 255,252,225,255
	shape39       = path lobe4LCore | strokeWidth 0 | fill color 255,252,225,255
	shape40       = path lobe4RCore | strokeWidth 0 | fill color 255,252,225,255
	shape41       = path lobe5LCore | strokeWidth 0 | fill color 255,252,225,255
	shape42       = path lobe5RCore | strokeWidth 0 | fill color 255,252,225,255
	; Center line (on top)
	shape43       = line 5, #CENTER_Y#, ( #WIDTH# - 5 ), #CENTER_Y#, #CENTER_Y# | strokeWidth 2 | strokeColor 255,255,255,255
	; Fake Paths
	lobe1LBlue    = 0,0 | lineTo 0,0,0,0
	lobe1LGreen   = 0,0 | lineTo 0,0,0,0
	lobe1LPink    = 0,0 | lineTo 0,0,0,0
	lobe1LCore    = 0,0 | lineTo 0,0,0,0
	lobe1RBlue    = 0,0 | lineTo 0,0,0,0
	lobe1RGreen   = 0,0 | lineTo 0,0,0,0
	lobe1RPink    = 0,0 | lineTo 0,0,0,0
	lobe1RCore    = 0,0 | lineTo 0,0,0,0
	lobe2LBlue    = 0,0 | lineTo 0,0,0,0
	lobe2LGreen   = 0,0 | lineTo 0,0,0,0
	lobe2LPink    = 0,0 | lineTo 0,0,0,0
	lobe2LCore    = 0,0 | lineTo 0,0,0,0
	lobe2RBlue    = 0,0 | lineTo 0,0,0,0
	lobe2RGreen   = 0,0 | lineTo 0,0,0,0
	lobe2RPink    = 0,0 | lineTo 0,0,0,0
	lobe2RCore    = 0,0 | lineTo 0,0,0,0
	lobe3LBlue    = 0,0 | lineTo 0,0,0,0
	lobe3LGreen   = 0,0 | lineTo 0,0,0,0
	lobe3LPink    = 0,0 | lineTo 0,0,0,0
	lobe3LCore    = 0,0 | lineTo 0,0,0,0
	lobe3RBlue    = 0,0 | lineTo 0,0,0,0
	lobe3RGreen   = 0,0 | lineTo 0,0,0,0
	lobe3RPink    = 0,0 | lineTo 0,0,0,0
	lobe3RCore    = 0,0 | lineTo 0,0,0,0
	lobe4LBlue    = 0,0 | lineTo 0,0,0,0
	lobe4LGreen   = 0,0 | lineTo 0,0,0,0
	lobe4LPink    = 0,0 | lineTo 0,0,0,0
	lobe4LCore    = 0,0 | lineTo 0,0,0,0
	lobe4RBlue    = 0,0 | lineTo 0,0,0,0
	lobe4RGreen   = 0,0 | lineTo 0,0,0,0
	lobe4RPink    = 0,0 | lineTo 0,0,0,0
	lobe4RCore    = 0,0 | lineTo 0,0,0,0
	lobe5LBlue    = 0,0 | lineTo 0,0,0,0
	lobe5LGreen   = 0,0 | lineTo 0,0,0,0
	lobe5LPink    = 0,0 | lineTo 0,0,0,0
	lobe5LCore    = 0,0 | lineTo 0,0,0,0
	lobe5RBlue    = 0,0 | lineTo 0,0,0,0
	lobe5RGreen   = 0,0 | lineTo 0,0,0,0
	lobe5RPink    = 0,0 | lineTo 0,0,0,0
	lobe5RCore    = 0,0 | lineTo 0,0,0,0
	updateDivider = -1
