; Colors shared by both themes, without the alpha when the script fades them.
[variables]
	ACCENT       = 64,156,255,255
	ON_ACCENT    = 255,255,255,255
	DOT_HOLIDAY  = 46,204,113
	DOT_BIRTHDAY = 175,82,222
	DOT_BILL     = 255,149,0
	DOT_EVENT    = 64,156,255
	MOON_SKY     = 28,36,66
	MOON_LIGHT   = 246,232,190


[cellstyle]
	shape = Rectangle 0,0,0,0 | StrokeWidth 0 | Fill Color 0,0,0,0


[weekdaystyle]
	fontFace    = "Segoe UI SemiBold"
	fontSize    = ( 8.5 * #SCALE# )
	fontColor   = #COLOR_MUTED#
	stringAlign = centerCenter
	antiAlias   = 1


[daystyle]
	fontFace    = "Segoe UI SemiBold"
	fontSize    = ( 10 * #SCALE# )
	fontColor   = #COLOR_TEXT#
	stringAlign = centerCenter
	w           = #CELL_W#
	h           = #CELL_H#
	solidColor  = 0,0,0,1
	antiAlias   = 1


[buttonstyle]
	fontFace    = "Segoe Fluent Icons"
	fontSize    = ( 9 * #SCALE# )
	fontColor   = #COLOR_TEXT#
	stringAlign = centerCenter
	w           = #BUTTON#
	h           = #BUTTON#
	solidColor  = 0,0,0,1
	antiAlias   = 1


; Lines of the detail card, shown by the script as the card opens
[detailstyle]
	fontFace      = "Segoe UI"
	fontSize      = ( 9.5 * #SCALE# )
	fontColor     = #COLOR_TEXT#
	x             = ( #GRID_X# + 14 * #SCALE# )
	w             = ( #CARD_W# - #INSET# * 2 - 14 * #SCALE# )
	clipString    = 2
	antiAlias     = 1
	inlineSetting = Color | #COLOR_MUTED#
	inlinePattern = (?!)
	; replaced by `lua/details.lua`
	hidden        = 1
