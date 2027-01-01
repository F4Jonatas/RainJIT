; Charts: one column of a character per band, clipped by the bars.
; Loaded by waves-skin.ini, chosen in the controls panel.
;
; @author F4Jonatas
; @license GPL v2.0 License


; Background, also used by the script of the skin.
[body]
	meter         = shape
	shape         = rectangle 0, 0, #WIDTH#, #HEIGHT#, #RADIUS# | fill color ffffff00 | strokeWidth 0
	w             = #WIDTH#
	h             = #HEIGHT#
	updateDivider = -1


; Container of the columns: its alpha is how strong the bars and peaks look.
[charts-mask]
	meter         = shape
	shape         = path bars  | strokeWidth 0 | fill color 255,255,255,170
	shape2        = path peaks | strokeWidth 0 | fill color 255,255,255,90
	bars          = 0,0 | lineTo 0,0
	peaks         = 0,0 | lineTo 0,0
	w             = #WIDTH#
	h             = #HEIGHT#
	updateDivider = -1


[charts-column]
	fontFace      = Segoe UI Symbol
	antiAlias     = 1
	accurateText  = 1
	stringAlign   = centerBottom
	y             = #HEIGHT#
	updateDivider = -1


[charts1]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts2]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts3]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts4]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts5]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts6]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts7]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts8]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts9]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts10]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts11]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts12]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts13]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts14]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts15]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts16]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts17]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts18]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts19]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts20]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts21]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts22]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts23]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts24]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts25]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts26]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts27]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts28]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts29]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts30]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts31]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts32]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts33]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts34]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts35]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts36]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts37]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts38]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts39]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts40]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts41]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts42]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts43]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts44]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts45]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts46]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts47]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts48]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts49]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts50]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts51]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts52]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts53]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts54]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts55]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts56]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts57]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts58]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts59]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts60]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts61]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts62]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts63]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts64]
	meter      = string
	meterStyle = charts-column
	container  = charts-mask


[charts-band1]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 0, #Bands# - 1 ) )


[charts-band2]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 1, #Bands# - 1 ) )


[charts-band3]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 2, #Bands# - 1 ) )


[charts-band4]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 3, #Bands# - 1 ) )


[charts-band5]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 4, #Bands# - 1 ) )


[charts-band6]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 5, #Bands# - 1 ) )


[charts-band7]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 6, #Bands# - 1 ) )


[charts-band8]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 7, #Bands# - 1 ) )


[charts-band9]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 8, #Bands# - 1 ) )


[charts-band10]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 9, #Bands# - 1 ) )


[charts-band11]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 10, #Bands# - 1 ) )


[charts-band12]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 11, #Bands# - 1 ) )


[charts-band13]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 12, #Bands# - 1 ) )


[charts-band14]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 13, #Bands# - 1 ) )


[charts-band15]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 14, #Bands# - 1 ) )


[charts-band16]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 15, #Bands# - 1 ) )


[charts-band17]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 16, #Bands# - 1 ) )


[charts-band18]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 17, #Bands# - 1 ) )


[charts-band19]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 18, #Bands# - 1 ) )


[charts-band20]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 19, #Bands# - 1 ) )


[charts-band21]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 20, #Bands# - 1 ) )


[charts-band22]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 21, #Bands# - 1 ) )


[charts-band23]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 22, #Bands# - 1 ) )


[charts-band24]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 23, #Bands# - 1 ) )


[charts-band25]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 24, #Bands# - 1 ) )


[charts-band26]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 25, #Bands# - 1 ) )


[charts-band27]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 26, #Bands# - 1 ) )


[charts-band28]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 27, #Bands# - 1 ) )


[charts-band29]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 28, #Bands# - 1 ) )


[charts-band30]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 29, #Bands# - 1 ) )


[charts-band31]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 30, #Bands# - 1 ) )


[charts-band32]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 31, #Bands# - 1 ) )


[charts-band33]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 32, #Bands# - 1 ) )


[charts-band34]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 33, #Bands# - 1 ) )


[charts-band35]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 34, #Bands# - 1 ) )


[charts-band36]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 35, #Bands# - 1 ) )


[charts-band37]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 36, #Bands# - 1 ) )


[charts-band38]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 37, #Bands# - 1 ) )


[charts-band39]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 38, #Bands# - 1 ) )


[charts-band40]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 39, #Bands# - 1 ) )


[charts-band41]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 40, #Bands# - 1 ) )


[charts-band42]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 41, #Bands# - 1 ) )


[charts-band43]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 42, #Bands# - 1 ) )


[charts-band44]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 43, #Bands# - 1 ) )


[charts-band45]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 44, #Bands# - 1 ) )


[charts-band46]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 45, #Bands# - 1 ) )


[charts-band47]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 46, #Bands# - 1 ) )


[charts-band48]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 47, #Bands# - 1 ) )


[charts-band49]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 48, #Bands# - 1 ) )


[charts-band50]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 49, #Bands# - 1 ) )


[charts-band51]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 50, #Bands# - 1 ) )


[charts-band52]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 51, #Bands# - 1 ) )


[charts-band53]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 52, #Bands# - 1 ) )


[charts-band54]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 53, #Bands# - 1 ) )


[charts-band55]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 54, #Bands# - 1 ) )


[charts-band56]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 55, #Bands# - 1 ) )


[charts-band57]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 56, #Bands# - 1 ) )


[charts-band58]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 57, #Bands# - 1 ) )


[charts-band59]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 58, #Bands# - 1 ) )


[charts-band60]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 59, #Bands# - 1 ) )


[charts-band61]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 60, #Bands# - 1 ) )


[charts-band62]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 61, #Bands# - 1 ) )


[charts-band63]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 62, #Bands# - 1 ) )


[charts-band64]
	measure = audioLevel
	parent  = measureAudio
	type    = band
	bandIdx = ( Min( 63, #Bands# - 1 ) )
