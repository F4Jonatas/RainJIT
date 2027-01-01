; body of the card, placed by the script: the banner, then the list, whose meters
; are clipped by the `list` container


[banner]
	meter  = shape
	shape  = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden = 1


[bannertext]
	meter       = string
	@inherit    = segoe-semibold-font | antialias
	stringAlign = leftCenter
	fontSize    = 9
	x           = ( #PAD# + 14 )
	hidden      = 1


[bannerbutton]
	meter  = shape
	x      = ( #WIDTH# - #PAD# - 80 )
	shape  = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden = 1


[bannerbuttontext]
	meter    = string
	@inherit = segoe-semibold-font | antialias | sPill
	x        = ( #WIDTH# - #PAD# - 45 )
	text     = Turn on
	hidden   = 1


[empty]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = centerCenter
	fontSize    = 9
	x           = ( #WIDTH# / 2 )
	hidden      = 1


[row1]
	meter     = shape
	container = list
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[name1]
	meter     = string
	@inherit  = segoe-semibold-font | antialias | sName
	container = list
	x         = ( #PAD# + 14 )
	hidden    = 1


[info1]
	meter     = string
	@inherit  = segoe-font | antialias | sInfo
	container = list
	x         = ( #PAD# + 14 )
	hidden    = 1


[pause1]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 110 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[pauseglyph1]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 98 )
	hidden    = 1


[cancel1]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 82 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[cancelglyph1]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 70 )
	text      = [\xE711]
	hidden    = 1


[expand1]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 54 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[expandglyph1]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 42 )
	hidden    = 1


[menu1]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 28 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[row2]
	meter     = shape
	container = list
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[name2]
	meter     = string
	@inherit  = segoe-semibold-font | antialias | sName
	container = list
	x         = ( #PAD# + 14 )
	hidden    = 1


[info2]
	meter     = string
	@inherit  = segoe-font | antialias | sInfo
	container = list
	x         = ( #PAD# + 14 )
	hidden    = 1


[pause2]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 110 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[pauseglyph2]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 98 )
	hidden    = 1


[cancel2]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 82 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[cancelglyph2]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 70 )
	text      = [\xE711]
	hidden    = 1


[expand2]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 54 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[expandglyph2]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 42 )
	hidden    = 1


[menu2]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 28 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[row3]
	meter     = shape
	container = list
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[name3]
	meter     = string
	@inherit  = segoe-semibold-font | antialias | sName
	container = list
	x         = ( #PAD# + 14 )
	hidden    = 1


[info3]
	meter     = string
	@inherit  = segoe-font | antialias | sInfo
	container = list
	x         = ( #PAD# + 14 )
	hidden    = 1


[pause3]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 110 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[pauseglyph3]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 98 )
	hidden    = 1


[cancel3]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 82 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[cancelglyph3]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 70 )
	text      = [\xE711]
	hidden    = 1


[expand3]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 54 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[expandglyph3]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 42 )
	hidden    = 1


[menu3]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 28 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[row4]
	meter     = shape
	container = list
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[name4]
	meter     = string
	@inherit  = segoe-semibold-font | antialias | sName
	container = list
	x         = ( #PAD# + 14 )
	hidden    = 1


[info4]
	meter     = string
	@inherit  = segoe-font | antialias | sInfo
	container = list
	x         = ( #PAD# + 14 )
	hidden    = 1


[pause4]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 110 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[pauseglyph4]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 98 )
	hidden    = 1


[cancel4]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 82 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[cancelglyph4]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 70 )
	text      = [\xE711]
	hidden    = 1


[expand4]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 54 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[expandglyph4]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 42 )
	hidden    = 1


[menu4]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 28 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[row5]
	meter     = shape
	container = list
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[name5]
	meter     = string
	@inherit  = segoe-semibold-font | antialias | sName
	container = list
	x         = ( #PAD# + 14 )
	hidden    = 1


[info5]
	meter     = string
	@inherit  = segoe-font | antialias | sInfo
	container = list
	x         = ( #PAD# + 14 )
	hidden    = 1


[pause5]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 110 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[pauseglyph5]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 98 )
	hidden    = 1


[cancel5]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 82 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[cancelglyph5]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 70 )
	text      = [\xE711]
	hidden    = 1


[expand5]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 54 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[expandglyph5]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 42 )
	hidden    = 1


[menu5]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 28 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[row6]
	meter     = shape
	container = list
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[name6]
	meter     = string
	@inherit  = segoe-semibold-font | antialias | sName
	container = list
	x         = ( #PAD# + 14 )
	hidden    = 1


[info6]
	meter     = string
	@inherit  = segoe-font | antialias | sInfo
	container = list
	x         = ( #PAD# + 14 )
	hidden    = 1


[pause6]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 110 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[pauseglyph6]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 98 )
	hidden    = 1


[cancel6]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 82 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[cancelglyph6]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 70 )
	text      = [\xE711]
	hidden    = 1


[expand6]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 54 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


[expandglyph6]
	meter     = string
	@inherit  = segoe-icons-font | antialias | sButtonGlyph
	container = list
	x         = ( #WIDTH# - #PAD# - 42 )
	hidden    = 1


[menu6]
	meter     = shape
	container = list
	x         = ( #WIDTH# - #PAD# - 28 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1


; details of the open cards

[label1]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value1]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label2]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value2]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label3]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value3]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label4]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value4]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label5]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value5]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label6]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value6]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label7]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value7]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label8]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value8]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label9]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value9]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label10]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value10]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label11]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value11]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label12]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value12]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label13]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value13]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label14]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value14]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label15]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value15]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label16]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value16]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label17]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value17]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label18]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value18]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label19]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value19]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[label20]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	fontSize    = 8
	x           = ( #PAD# + 14 )
	hidden      = 1


[value20]
	meter       = string
	@inherit    = segoe-font | antialias
	container   = list
	stringAlign = leftCenter
	clipString  = 1
	fontSize    = 8
	x           = ( #PAD# + 114 )
	w           = ( #WIDTH# - #PAD# * 2 - 128 )
	h           = 16
	hidden      = 1


[scrollbar]
	meter     = shape
	container = list
	x         = ( #WIDTH# - 5 )
	shape     = Rectangle 0,0,0,0 | StrokeWidth 0
	hidden    = 1
