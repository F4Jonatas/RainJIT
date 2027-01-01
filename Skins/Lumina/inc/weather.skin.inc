
[weatherCard]
	meter    = shape
	group    = weather
	x        = 12
	y        = 44
	shape    = Rectangle 0.5,0.5,415,103,8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2   = Rectangle 1,1,414,102,8 | Fill RadialGradient glow | StrokeWidth 0
	glow     = 0,0,0,0,1,1 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0
	; glow from the top left corner, the script replaces COLOR
	glowBase = -208,-52,0,0,260,130 | COLOR,75 ; 0.0 | COLOR,0 ; 1.0


[currentIcon]
	meter               = image
	meterStyle          = antialias
	group               = weather
	imageName           = Icons\partly_cloudy_day.png
	x                   = 24
	y                   = 54
	w                   = 48
	h                   = 48
	preserveAspectRatio = 1


[currentTemp]
	meter      = string
	meterStyle = segoe-semibold-font | antialias | sTitle
	group      = weather
	x          = 80
	y          = 79
	fontSize   = 28


[currentCondition]
	meter      = string
	meterStyle = segoe-semibold-font | antialias | sText
	group      = weather
	x          = 26
	y          = 116
	w          = 200
	h          = 19
	clipString = 1


[currentDetails]
	meter      = string
	meterStyle = segoe-font | antialias | sMuted
	group      = weather
	x          = 26
	y          = 134
	w          = 200
	h          = 17
	clipString = 1


; shape = track, shape2 = progress and shape3 = sun, both written by the script.
; Start and end are one diameter apart, so the radius is never enlarged.
[sunArc]
	meter  = shape
	group  = weather
	x      = ( 332 - #SunArcR# - #SunArcPad# )
	y      = ( 122 - #SunArcR# - #SunArcPad# )
	w      = ( 2 * ( #SunArcR# + #SunArcPad# ) )
	h      = ( #SunArcR# + 2 * #SunArcPad# )
	shape  = Arc #SunArcPad#,( #SunArcR# + #SunArcPad# ),( 2 * #SunArcR# + #SunArcPad# ),( #SunArcR# + #SunArcPad# ),#SunArcR#,#SunArcR#,0,0,0 | StrokeWidth 2.0 | Stroke Color 255,255,255,45 | StrokeStartCap Round | StrokeEndCap Round | Fill Color 0,0,0,0
	shape2 = Ellipse 0,0,0 | Fill Color 0,0,0,0 | StrokeWidth 0
	shape3 = Ellipse 0,0,0 | Fill Color 0,0,0,0 | StrokeWidth 0


[daylight]
	meter       = string
	meterStyle  = segoe-semibold-font | antialias | sMuted
	group       = weather
	stringAlign = centerCenter
	x           = 332
	y           = 108


[sunrise]
	meter       = string
	meterStyle  = segoe-font | antialias | sMuted
	group       = weather
	stringAlign = centerCenter
	x           = 274
	y           = 136


[sunset]
	meter       = string
	meterStyle  = segoe-font | antialias | sMuted
	group       = weather
	stringAlign = centerCenter
	x           = 390
	y           = 136
