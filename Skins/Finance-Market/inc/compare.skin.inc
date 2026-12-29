; meters of `compare.ini`, the script `lua\compare.lua` fills them

[sButton]
	stringAlign = centerCenter
	fontSize    = 8
	fontColor   = #COLOR_TEXT#

[sScale]
	stringAlign = rightCenter
	fontSize    = 8
	fontColor   = #COLOR_MUTED#

[sDate]
	stringAlign = centerCenter
	fontSize    = 8
	fontColor   = #COLOR_MUTED#

[sLegend]
	stringAlign = leftCenter
	fontSize    = 8
	fontColor   = #COLOR_TEXT#
	solidColor  = 0,0,0,1

[sTip]
	stringAlign = leftCenter
	fontSize    = 8
	fontColor   = #COLOR_TEXT#


[period1]
	meter = shape
	x     = 20
	y     = 44
	shape = Rectangle 0.5,0.5,65,21,4 | Fill Color 0,0,0,1 | StrokeWidth 1 | Stroke Color 255,255,255,70

[periodText1]
	meter      = string
	meterStyle = segoe-font | antialias | sButton
	x          = 53
	y          = 55
	text       = 1 month

[period2]
	meter = shape
	x     = 90
	y     = 44
	shape = Rectangle 0.5,0.5,65,21,4 | Fill Color 0,0,0,1 | StrokeWidth 1 | Stroke Color 255,255,255,70

[periodText2]
	meter      = string
	meterStyle = segoe-font | antialias | sButton
	x          = 123
	y          = 55
	text       = 3 months

[period3]
	meter = shape
	x     = 160
	y     = 44
	shape = Rectangle 0.5,0.5,65,21,4 | Fill Color 0,0,0,1 | StrokeWidth 1 | Stroke Color 255,255,255,70

[periodText3]
	meter      = string
	meterStyle = segoe-font | antialias | sButton
	x          = 193
	y          = 55
	text       = 6 months

[period4]
	meter = shape
	x     = 230
	y     = 44
	shape = Rectangle 0.5,0.5,65,21,4 | Fill Color 0,0,0,1 | StrokeWidth 1 | Stroke Color 255,255,255,70

[periodText4]
	meter      = string
	meterStyle = segoe-font | antialias | sButton
	x          = 263
	y          = 55
	text       = 12 months

[period5]
	meter = shape
	x     = 300
	y     = 44
	shape = Rectangle 0.5,0.5,49,21,4 | Fill Color 0,0,0,1 | StrokeWidth 1 | Stroke Color 255,255,255,70

[periodText5]
	meter      = string
	meterStyle = segoe-font | antialias | sButton
	x          = 325
	y          = 55
	text       = All


; the almost invisible fill takes the mouse on the whole area
[chart]
	meter = shape
	x     = #CHART_X#
	y     = #CHART_Y#
	shape = Rectangle 0,0,#CHART_W#,#CHART_H# | Fill Color 0,0,0,1 | StrokeWidth 0

[guide]
	meter  = shape
	x      = #CHART_X#
	y      = #CHART_Y#
	hidden = 1
	shape  = Rectangle 0,0,1,#CHART_H# | Fill Color 255,255,255,150 | StrokeWidth 0


[scale1]
	meter      = string
	meterStyle = segoe-font | antialias | sScale
	x          = ( #CHART_X# - 8 )

[scale2]
	meter      = string
	meterStyle = segoe-font | antialias | sScale
	x          = ( #CHART_X# - 8 )

[scale3]
	meter      = string
	meterStyle = segoe-font | antialias | sScale
	x          = ( #CHART_X# - 8 )

[scale4]
	meter      = string
	meterStyle = segoe-font | antialias | sScale
	x          = ( #CHART_X# - 8 )

[scale5]
	meter      = string
	meterStyle = segoe-font | antialias | sScale
	x          = ( #CHART_X# - 8 )

[scale6]
	meter      = string
	meterStyle = segoe-font | antialias | sScale
	x          = ( #CHART_X# - 8 )

[scale7]
	meter      = string
	meterStyle = segoe-font | antialias | sScale
	x          = ( #CHART_X# - 8 )

[scale8]
	meter      = string
	meterStyle = segoe-font | antialias | sScale
	x          = ( #CHART_X# - 8 )

[scale9]
	meter      = string
	meterStyle = segoe-font | antialias | sScale
	x          = ( #CHART_X# - 8 )


; the first one is the newest day, at the right edge
[date1]
	meter       = string
	meterStyle  = segoe-font | antialias | sDate
	stringAlign = rightCenter
	y           = ( #CHART_Y# + #CHART_H# + 14 )

[date2]
	meter      = string
	meterStyle = segoe-font | antialias | sDate
	y          = ( #CHART_Y# + #CHART_H# + 14 )

[date3]
	meter      = string
	meterStyle = segoe-font | antialias | sDate
	y          = ( #CHART_Y# + #CHART_H# + 14 )

[date4]
	meter      = string
	meterStyle = segoe-font | antialias | sDate
	y          = ( #CHART_Y# + #CHART_H# + 14 )

[date5]
	meter      = string
	meterStyle = segoe-font | antialias | sDate
	y          = ( #CHART_Y# + #CHART_H# + 14 )

[date6]
	meter      = string
	meterStyle = segoe-font | antialias | sDate
	y          = ( #CHART_Y# + #CHART_H# + 14 )


[legendMark1]
	meter = shape
	x     = 20
	y     = 409
	shape = Rectangle 0,0,14,2 | Fill Color 90,90,90 | StrokeWidth 0

[legend1]
	meter      = string
	meterStyle = segoe-font | antialias | sLegend
	x          = 38
	y          = 410

[legendMark2]
	meter = shape
	x     = 110
	y     = 409
	shape = Rectangle 0,0,14,2 | Fill Color 90,90,90 | StrokeWidth 0

[legend2]
	meter      = string
	meterStyle = segoe-font | antialias | sLegend
	x          = 128
	y          = 410

[legendMark3]
	meter = shape
	x     = 200
	y     = 409
	shape = Rectangle 0,0,14,2 | Fill Color 90,90,90 | StrokeWidth 0

[legend3]
	meter      = string
	meterStyle = segoe-font | antialias | sLegend
	x          = 218
	y          = 410

[legendMark4]
	meter = shape
	x     = 290
	y     = 409
	shape = Rectangle 0,0,14,2 | Fill Color 90,90,90 | StrokeWidth 0

[legend4]
	meter      = string
	meterStyle = segoe-font | antialias | sLegend
	x          = 308
	y          = 410

[legendMark5]
	meter = shape
	x     = 396
	y     = 409
	shape = Rectangle 0,0,14,2 | Fill Color 90,90,90 | StrokeWidth 0

[legend5]
	meter      = string
	meterStyle = segoe-font | antialias | sLegend
	x          = 414
	y          = 410

[legendMark6]
	meter = shape
	x     = 486
	y     = 409
	shape = Rectangle 0,0,14,2 | Fill Color 90,90,90 | StrokeWidth 0

[legend6]
	meter      = string
	meterStyle = segoe-font | antialias | sLegend
	x          = 504
	y          = 410

[legendMark7]
	meter = shape
	x     = 576
	y     = 409
	shape = Rectangle 0,0,14,2 | Fill Color 90,90,90 | StrokeWidth 0

[legend7]
	meter      = string
	meterStyle = segoe-font | antialias | sLegend
	x          = 594
	y          = 410

[legendMark8]
	meter = shape
	x     = 666
	y     = 409
	shape = Rectangle 0,0,14,2 | Fill Color 90,90,90 | StrokeWidth 0

[legend8]
	meter      = string
	meterStyle = segoe-font | antialias | sLegend
	x          = 684
	y          = 410


; box with the values of the day under the mouse, over everything else
[tip]
	meter  = shape
	hidden = 1
	y      = ( #CHART_Y# + 6 )
	shape  = Rectangle 0.5,0.5,( #TIP_W# - 1 ),40,8 | Fill Color 20,20,20,245 | StrokeWidth 1 | Stroke Color 255,255,255,48

[tipDate]
	meter      = string
	meterStyle = segoe-semibold-font | antialias | sTip
	hidden     = 1

[tipRow1]
	meter      = string
	meterStyle = segoe-font | antialias | sTip
	hidden     = 1

[tipRow2]
	meter      = string
	meterStyle = segoe-font | antialias | sTip
	hidden     = 1

[tipRow3]
	meter      = string
	meterStyle = segoe-font | antialias | sTip
	hidden     = 1

[tipRow4]
	meter      = string
	meterStyle = segoe-font | antialias | sTip
	hidden     = 1

[tipRow5]
	meter      = string
	meterStyle = segoe-font | antialias | sTip
	hidden     = 1

[tipRow6]
	meter      = string
	meterStyle = segoe-font | antialias | sTip
	hidden     = 1

[tipRow7]
	meter      = string
	meterStyle = segoe-font | antialias | sTip
	hidden     = 1

[tipRow8]
	meter      = string
	meterStyle = segoe-font | antialias | sTip
	hidden     = 1
