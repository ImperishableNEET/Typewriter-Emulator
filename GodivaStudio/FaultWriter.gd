extends "res://Writer.gd"
## Separate writer and ink buffer. No access to the operator's document.
const Drive=preload("res://EscapementDrive.gd")
const Esc=preload("res://Escapement.gd")
var steps=1

func trip_depth(key:String,left:float,right:float)->float:
	var bar=meta.bars[key]
	if left==right and left==Esc.TRIP_MM:return bar.trip_fraction
	var lo=INF
	var hi=-INF
	for b in meta.bars.values():
		lo=minf(lo,b.pivot[0])
		hi=maxf(hi,b.pivot[0])
	var gap=lerpf(left,right,inverse_lerp(lo,hi,bar.pivot[0]))
	return Esc.pickup_depth(bar,gap)

func advance():
	for i in steps:super.advance()

func specimen(text:String,reach:float,delay_ms:float,affected:int,left:=4.,right:=4.)->Dictionary:
	reset("Letter",false,false)
	data.seed=351
	data.alignment=0.
	data.mechanical=false
	data.freshness=1.
	var trace=[]
	var trial=Drive.new()
	trial.catch_delay=delay_ms*.001
	trial.cycle(.15)
	var skipped=0
	var piled=0
	var index=0
	for ch in text:
		var before=int(data.col)
		var use=affected==0 or affected==index+1
		var pickup=0.
		if ch!=" ":
			if not mappings.has(ch):return {"error":"No Godiva key for "+ch}
			pickup=trip_depth(mappings[ch][0],left,right)
		# A short universal-bar stroke can fail to trip even though ink
		# reaches paper. Space uses its independent input to the same dogs.
		steps=1
		if use:
			if pickup>reach:steps=0
			else:steps+=trial.missed_teeth
		var event=action(ch,1000+index*300,true,false,.8,true)
		var actual=int(data.col)-before
		var dead=not event.is_empty() and event.glyph in machine_profile.keyboard.DEAD_FACES
		if not dead:
			if actual==0:piled+=1
			if actual>1:skipped+=actual-1
		trace.append({"advance":actual,"col":before,"dead":dead,"pickup":pickup})
		index+=1
	# Render the original atlas into just the test strip, at double resolution.
	var strip=Image.create(PITCH*44,74,false,Image.FORMAT_RGBA8)
	var copy=Image.create(PITCH*44,74,false,Image.FORMAT_RGBA8)
	strip.fill(Color("#f5f0df"))
	for e in data.events:
		var mark=e.duplicate()
		mark.alpha=1.
		mark.dx-=MARGIN-8
		mark.dy-=BASE-21
		stamp(mark,strip,copy,2)
	return {"trace":trace,"strip":strip,"skips":skipped,"piles":piled,"arrival":maxf(0.,trial.first_arrival*1000.)}
