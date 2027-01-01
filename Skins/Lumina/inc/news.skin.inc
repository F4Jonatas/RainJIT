[newscard]
	meter  = shape
	group  = news
	x      = 12
	y      = 384
	shape  = Rectangle 0.5,0.5,415,207,8 | Fill Color #COLOR_CARD# | StrokeWidth 1 | Stroke Color #COLOR_BORDER#
	shape2 = Rectangle 14,39,388,1.2 | Fill Color #AccentColor#,150 | StrokeWidth 0


[feedtitle]
	meter      = string
	@inherit   = segoe-semibold-font | antialias | sTitle
	group      = news
	x          = 26
	y          = 404
	w          = 320
	h          = 24
	clipString = 1
	solidColor = 0,0,0,1


[btnprev]
	meter = shape
	group = news
	x     = 363
	y     = 392
	shape = Ellipse 12,12,12 | Fill Color 255,255,255,16 | StrokeWidth 0


[iconprev]
	meter    = string
	@inherit = antialias | sGlyph
	group    = news
	x        = 375
	y        = 404
	fontSize = 8


[btnnext]
	meter = shape
	group = news
	x     = 391
	y     = 392
	shape = Ellipse 12,12,12 | Fill Color 255,255,255,16 | StrokeWidth 0


[iconnext]
	meter    = string
	@inherit = antialias | sGlyph
	group    = news
	x        = 403
	y        = 404
	fontSize = 8


[news1]
	meter    = string
	@inherit = segoe-font | antialias | sNews
	group    = news
	x        = 26
	y        = 438


[news2]
	meter    = string
	@inherit = segoe-font | antialias | sNews
	group    = news
	x        = 26
	y        = 461


[news3]
	meter    = string
	@inherit = segoe-font | antialias | sNews
	group    = news
	x        = 26
	y        = 484


[news4]
	meter    = string
	@inherit = segoe-font | antialias | sNews
	group    = news
	x        = 26
	y        = 507


[news5]
	meter    = string
	@inherit = segoe-font | antialias | sNews
	group    = news
	x        = 26
	y        = 530


[news6]
	meter    = string
	@inherit = segoe-font | antialias | sNews
	group    = news
	x        = 26
	y        = 553


; track and thumb, written by the script
[newsscroll]
	meter  = shape
	group  = news
	x      = 421
	y      = 427
	shape  = Rectangle 0,0,0,0 | StrokeWidth 0
	shape2 = Rectangle 0,0,0,0 | StrokeWidth 0


[dot1]
	meter = shape
	group = news
	x     = 26
	y     = 567
	shape = Ellipse 9,9,9 | Fill Color 255,255,255,16 | StrokeWidth 0


[dottext1]
	meter    = string
	@inherit = segoe-semibold-font | antialias | sDotText
	group    = news
	x        = 35
	y        = 576
	text     = 1


[dot2]
	meter = shape
	group = news
	x     = 49
	y     = 567
	shape = Ellipse 9,9,9 | Fill Color 255,255,255,16 | StrokeWidth 0


[dottext2]
	meter    = string
	@inherit = segoe-semibold-font | antialias | sDotText
	group    = news
	x        = 58
	y        = 576
	text     = 2


[dot3]
	meter = shape
	group = news
	x     = 72
	y     = 567
	shape = Ellipse 9,9,9 | Fill Color 255,255,255,16 | StrokeWidth 0


[dottext3]
	meter    = string
	@inherit = segoe-semibold-font | antialias | sDotText
	group    = news
	x        = 81
	y        = 576
	text     = 3


[dot4]
	meter = shape
	group = news
	x     = 95
	y     = 567
	shape = Ellipse 9,9,9 | Fill Color 255,255,255,16 | StrokeWidth 0


[dottext4]
	meter    = string
	@inherit = segoe-semibold-font | antialias | sDotText
	group    = news
	x        = 104
	y        = 576
	text     = 4


[dot5]
	meter = shape
	group = news
	x     = 118
	y     = 567
	shape = Ellipse 9,9,9 | Fill Color 255,255,255,16 | StrokeWidth 0


[dottext5]
	meter    = string
	@inherit = segoe-semibold-font | antialias | sDotText
	group    = news
	x        = 127
	y        = 576
	text     = 5


[dot6]
	meter = shape
	group = news
	x     = 141
	y     = 567
	shape = Ellipse 9,9,9 | Fill Color 255,255,255,16 | StrokeWidth 0


[dottext6]
	meter    = string
	@inherit = segoe-semibold-font | antialias | sDotText
	group    = news
	x        = 150
	y        = 576
	text     = 6


[dot7]
	meter = shape
	group = news
	x     = 164
	y     = 567
	shape = Ellipse 9,9,9 | Fill Color 255,255,255,16 | StrokeWidth 0


[dottext7]
	meter    = string
	@inherit = segoe-semibold-font | antialias | sDotText
	group    = news
	x        = 173
	y        = 576
	text     = 7


[feedstatus]
	meter       = string
	@inherit    = segoe-font | antialias | sMuted
	group       = news
	stringAlign = rightCenter
	x           = 354
	y           = 576
	text        = Loading...


[btnrotate]
	meter = shape
	group = news
	x     = 364
	y     = 567
	shape = Rectangle 0,0,50,18,9 | Fill Color 255,255,255,16 | StrokeWidth 0


[textrotate]
	meter    = string
	@inherit = segoe-semibold-font | antialias | sDotText
	group    = news
	x        = 389
	y        = 576
