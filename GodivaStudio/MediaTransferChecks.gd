extends SceneTree
const Writer := preload("res://Writer.gd")
const Strip := preload("res://machines/RibbonSlack.gd")
var offset := 0.
var failures := 0

func check(ok: bool, msg: String):
	if not ok:
		failures += 1
		push_error(msg)

func _initialize():
	call_deferred("run")

func shift_mm() -> float:
	return offset

func run():
	for name in ["godiva", "hilda"]:
		var profile = load("res://machines/%s/%s.tres" % [name,name.capitalize()])
		var samples := []
		for dy in [0.,7.,25.]:
			var w := Writer.new(profile.load_manifest(),profile)
			w.data.seed = 825
			w.data.alignment = 0.
			w.data.touch = 0.
			w.data.carbon = true
			w.ribbon_contact_shift = shift_mm
			offset = 0.
			var mark := w.action("m",1000,true,false,.95)
			offset = dy
			w.deposit(mark)
			var ink := w.raster.get_data()
			check(w.export_image(false,1).get_data()==ink,"Archive uses the struck band")
			var wear := 0.
			for value in w.data.wear.values(): wear += float(value)
			samples.append([ink,w.carbon_page.get_data(),mark.dx,mark.dy,wear])
		check(samples[0][0] != samples[1][0] and samples[1][0] != samples[2][0], name+" sees differently registered bands")
		check(samples[0][1]==samples[1][1] and samples[0][1]==samples[2][1], name+" retains carbon pressure when the ribbon misses")
		check(samples[0][2]==samples[2][2] and samples[0][3]==samples[2][3],name+" keeps the same type guide")
		check(samples[0][4]>0. and samples[2][4]==0.,name+" spends no ink from an uncovered ribbon")
	var bows := []
	for kind in [Strip.WOVEN,Strip.FILM,Strip.LIFT_OFF]:
		var s := Strip.new(kind)
		s.begin(.5,1.)
		s.drag(Vector3.UP*.35)
		s.finish(false)
		s.tick(.35)
		bows.append(s.offset_at(.5))
		check(s.offset_at(0.) == Vector3.ZERO and s.offset_at(1.) == Vector3.ZERO,"Guides retain both ends")
		s.advance(-1.)
		s.tick(3.)
		check(not s.active(),"Feed in either direction tightens the span")
	check(bows[0].distance_to(bows[1])>.01 and bows[1].distance_to(bows[2])>.01,"Material choice changes settling under the same pull")
	if failures==0: print("MEDIA_TRANSFER_OK")
	quit(1 if failures else 0)
