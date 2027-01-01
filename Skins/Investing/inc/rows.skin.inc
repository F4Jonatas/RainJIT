[row1]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 0 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge1]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 0 - #SCROLL# + #ROW_H# / 2 )


[ticker1]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 0 - #SCROLL# + #ROW_H# / 2 - 6 )


[name1]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 0 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark1]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 0 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price1]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 0 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change1]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 0 - #SCROLL# + #ROW_H# / 2 + 9 )


[session1]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 0 - #SCROLL# + #ROW_H# / 2 - 6 )


[row2]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 1 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge2]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 1 - #SCROLL# + #ROW_H# / 2 )


[ticker2]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 1 - #SCROLL# + #ROW_H# / 2 - 6 )


[name2]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 1 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark2]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 1 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price2]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 1 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change2]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 1 - #SCROLL# + #ROW_H# / 2 + 9 )


[session2]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 1 - #SCROLL# + #ROW_H# / 2 - 6 )


[row3]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 2 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge3]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 2 - #SCROLL# + #ROW_H# / 2 )


[ticker3]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 2 - #SCROLL# + #ROW_H# / 2 - 6 )


[name3]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 2 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark3]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 2 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price3]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 2 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change3]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 2 - #SCROLL# + #ROW_H# / 2 + 9 )


[session3]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 2 - #SCROLL# + #ROW_H# / 2 - 6 )


[row4]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 3 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge4]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 3 - #SCROLL# + #ROW_H# / 2 )


[ticker4]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 3 - #SCROLL# + #ROW_H# / 2 - 6 )


[name4]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 3 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark4]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 3 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price4]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 3 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change4]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 3 - #SCROLL# + #ROW_H# / 2 + 9 )


[session4]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 3 - #SCROLL# + #ROW_H# / 2 - 6 )


[row5]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 4 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge5]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 4 - #SCROLL# + #ROW_H# / 2 )


[ticker5]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 4 - #SCROLL# + #ROW_H# / 2 - 6 )


[name5]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 4 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark5]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 4 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price5]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 4 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change5]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 4 - #SCROLL# + #ROW_H# / 2 + 9 )


[session5]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 4 - #SCROLL# + #ROW_H# / 2 - 6 )


[row6]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 5 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge6]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 5 - #SCROLL# + #ROW_H# / 2 )


[ticker6]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 5 - #SCROLL# + #ROW_H# / 2 - 6 )


[name6]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 5 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark6]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 5 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price6]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 5 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change6]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 5 - #SCROLL# + #ROW_H# / 2 + 9 )


[session6]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 5 - #SCROLL# + #ROW_H# / 2 - 6 )


[row7]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 6 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge7]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 6 - #SCROLL# + #ROW_H# / 2 )


[ticker7]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 6 - #SCROLL# + #ROW_H# / 2 - 6 )


[name7]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 6 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark7]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 6 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price7]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 6 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change7]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 6 - #SCROLL# + #ROW_H# / 2 + 9 )


[session7]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 6 - #SCROLL# + #ROW_H# / 2 - 6 )


[row8]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 7 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge8]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 7 - #SCROLL# + #ROW_H# / 2 )


[ticker8]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 7 - #SCROLL# + #ROW_H# / 2 - 6 )


[name8]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 7 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark8]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 7 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price8]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 7 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change8]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 7 - #SCROLL# + #ROW_H# / 2 + 9 )


[session8]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 7 - #SCROLL# + #ROW_H# / 2 - 6 )


[row9]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 8 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge9]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 8 - #SCROLL# + #ROW_H# / 2 )


[ticker9]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 8 - #SCROLL# + #ROW_H# / 2 - 6 )


[name9]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 8 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark9]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 8 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price9]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 8 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change9]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 8 - #SCROLL# + #ROW_H# / 2 + 9 )


[session9]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 8 - #SCROLL# + #ROW_H# / 2 - 6 )


[row10]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 9 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge10]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 9 - #SCROLL# + #ROW_H# / 2 )


[ticker10]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 9 - #SCROLL# + #ROW_H# / 2 - 6 )


[name10]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 9 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark10]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 9 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price10]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 9 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change10]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 9 - #SCROLL# + #ROW_H# / 2 + 9 )


[session10]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 9 - #SCROLL# + #ROW_H# / 2 - 6 )


[row11]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 10 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge11]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 10 - #SCROLL# + #ROW_H# / 2 )


[ticker11]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 10 - #SCROLL# + #ROW_H# / 2 - 6 )


[name11]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 10 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark11]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 10 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price11]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 10 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change11]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 10 - #SCROLL# + #ROW_H# / 2 + 9 )


[session11]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 10 - #SCROLL# + #ROW_H# / 2 - 6 )


[row12]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 11 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge12]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 11 - #SCROLL# + #ROW_H# / 2 )


[ticker12]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 11 - #SCROLL# + #ROW_H# / 2 - 6 )


[name12]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 11 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark12]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 11 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price12]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 11 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change12]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 11 - #SCROLL# + #ROW_H# / 2 + 9 )


[session12]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 11 - #SCROLL# + #ROW_H# / 2 - 6 )


[row13]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 12 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge13]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 12 - #SCROLL# + #ROW_H# / 2 )


[ticker13]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 12 - #SCROLL# + #ROW_H# / 2 - 6 )


[name13]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 12 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark13]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 12 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price13]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 12 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change13]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 12 - #SCROLL# + #ROW_H# / 2 + 9 )


[session13]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 12 - #SCROLL# + #ROW_H# / 2 - 6 )


[row14]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 13 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge14]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 13 - #SCROLL# + #ROW_H# / 2 )


[ticker14]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 13 - #SCROLL# + #ROW_H# / 2 - 6 )


[name14]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 13 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark14]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 13 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price14]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 13 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change14]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 13 - #SCROLL# + #ROW_H# / 2 + 9 )


[session14]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 13 - #SCROLL# + #ROW_H# / 2 - 6 )


[row15]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 14 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge15]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 14 - #SCROLL# + #ROW_H# / 2 )


[ticker15]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 14 - #SCROLL# + #ROW_H# / 2 - 6 )


[name15]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 14 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark15]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 14 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price15]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 14 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change15]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 14 - #SCROLL# + #ROW_H# / 2 + 9 )


[session15]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 14 - #SCROLL# + #ROW_H# / 2 - 6 )


[row16]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 15 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge16]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 15 - #SCROLL# + #ROW_H# / 2 )


[ticker16]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 15 - #SCROLL# + #ROW_H# / 2 - 6 )


[name16]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 15 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark16]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 15 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price16]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 15 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change16]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 15 - #SCROLL# + #ROW_H# / 2 + 9 )


[session16]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 15 - #SCROLL# + #ROW_H# / 2 - 6 )


[row17]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = #PAD#
	y                = ( #STEP# * 16 - #SCROLL# )
	shape            = Rectangle 0.5,0.5,( #CARD_W# - 1 ),( #ROW_H# - 1 ),8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2           = Rectangle 1,1,100,( #ROW_H# - 2 ),8 | Fill RadialGradient glow | StrokeWidth 0
	shape3           = Rectangle 10,( ( #ROW_H# - 24 ) / 2 ),24,24,7 | Fill Color 90,90,90 | StrokeWidth 0
	glow             = -29,20,0,0,50,26 | 0,0,0,0 ; 0.0 | 0,0,0,0 ; 1.0


[badge17]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sBadge
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 22 )
	y                = ( #STEP# * 16 - #SCROLL# + #ROW_H# / 2 )


[ticker17]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sTicker
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 16 - #SCROLL# + #ROW_H# / 2 - 6 )


[name17]
	meter            = string
	meterStyle       = segoe-font | antialias | sName
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 44 )
	y                = ( #STEP# * 16 - #SCROLL# + #ROW_H# / 2 + 9 )


[spark17]
	meter            = shape
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 152 )
	y                = ( #STEP# * 16 - #SCROLL# + ( #ROW_H# - #SPARK_H# ) / 2 )
	shape            = Rectangle 0,0,#SPARK_W#,#SPARK_H# | Fill Color 0,0,0,0 | StrokeWidth 0


[price17]
	meter            = string
	meterStyle       = segoe-font | antialias | sPrice
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 16 - #SCROLL# + #ROW_H# / 2 - 6 )
	text             = ...


[change17]
	meter            = string
	meterStyle       = segoe-semibold-font | antialias | sChange
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 392 )
	y                = ( #STEP# * 16 - #SCROLL# + #ROW_H# / 2 + 9 )


[session17]
	meter            = string
	meterStyle       = antialias | sIcon
	container        = list
	group            = rows
	dynamicVariables = 1
	x                = ( #PAD# + 262 )
	y                = ( #STEP# * 16 - #SCROLL# + #ROW_H# / 2 - 6 )
