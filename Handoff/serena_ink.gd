extends SceneTree
## Run in a disposable profile with INK_ORACLE pointing to the original
## SerenaInk.gd from dfcb3c2. Keep the original outside res://.
const Ink := preload("res://machines/serena/SerenaInk.gd")
var failed := false
var sheet
var current := Ink.new()
var original
var marks: Array[Dictionary] = []
var comparisons := 0

func verify_desk(desk, label: String):
	render(original, sheet.marks)
	verify(label + " platen", desk.view.paper_ink, original)
	verify(label + " reader", sheet.display_ink(), original)

func test_replay(desk):
	desk.set_process(false)
	desk.set_motor_power(true)
	var machine = desk.mechanism
	machine.tick(1.)
	machine.impressions.assign(marks)
	machine.line = 47.
	desk.locate(192)
	machine.tick(1.)
	desk.strike_key("x")
	machine.tick(1.)
	desk.refresh_display()
	verify_desk(desk,"original strike")
	desk.strike_key("correct")
	machine.tick(1.)
	desk.strike_key("x")
	machine.tick(1.)
	if machine.impressions.back().get("kind") != "lift":
		failed = true
		push_error("Expected correction tape contact")
	var contact: float = machine.timing("contact")
	for at in [contact-.001,contact+.001,contact-.001,0.,1.]:
		desk.seek(at)
		desk.refresh_display()
		verify_desk(desk,"correction replay %.4f" % at)
	desk.stop_replay()
	desk.strike_key("t")
	machine.tick(1.)
	desk.refresh_display()
	verify_desk(desk,"replacement")
	desk.glyph_sources.button_pressed = true
	var blue = original.get_script().new()
	blue.tint_inferred(Color("#48738a"))
	render(blue,sheet.marks)
	verify("diagnostic reader",sheet.display_ink(),blue)
	verify("unmodified platen",desk.view.paper_ink,original)
	desk.glyph_sources.button_pressed = false
	verify_desk(desk,"normal reader restored")
	desk.set_motor_power(false)
	desk.machine_audio.silence()
	await create_timer(.15).timeout


func _initialize():
	call_deferred("run")

func render(ink, data: Array[Dictionary], postcard := false) -> bool:
	return ink.update(data, sheet.atlas, sheet.glyphs, sheet.source_baseline, sheet.inferred_glyphs, postcard)

func verify(label: String, ink, reference):
	comparisons += 1
	var valid: bool = (ink.texture == null) == (reference.texture == null)
	if valid and ink.texture:
		valid = ink.left_pixel == reference.left_pixel and ink.first_line == reference.first_line
		valid = valid and ink.texture.get_size() == reference.texture.get_size()
		valid = valid and ink.texture.get_image().get_data() == reference.texture.get_image().get_data()
	if not valid:
		failed = true
		push_error("Ink mismatch at " + label)

func compare(label: String, postcard := false):
	render(current, marks, postcard)
	render(original, marks, postcard)
	verify(label, current, original)

func report(label: String, times: Array):
	times.sort()
	print(label, " median_us=", times[times.size()/2], " p95_us=", times[ceili(times.size()*.95)-1])

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	var source := GDScript.new()
	source.source_code = FileAccess.get_file_as_string(OS.get_environment("INK_ORACLE"))
	if source.source_code.is_empty() or source.reload() != OK:
		quit(2)
		return
	original = source.new()
	change_scene_to_file("res://machines/serena/SerenaDesk.tscn")
	for i in 5: await process_frame
	var desk = current_scene
	sheet = desk.sheet
	var text := "The quick brown fox jumps over the lazy dog. "
	for row in 48:
		for col in 80:
			var face := text[(row+col)%text.length()]
			if face != " ":
				marks.append({"face":face, "position":-480+col*12, "line":row})
	compare("full sheet")
	print("Full page ", marks.size(), " impressions, ", current.texture.get_size())
	var before := []
	var after := []
	for i in 24:
		marks.append({"face":"X", "position":-480+12*i, "line":47})
		var start := Time.get_ticks_usec()
		render(original, marks)
		before.append(Time.get_ticks_usec()-start)
		start = Time.get_ticks_usec()
		render(current, marks)
		after.append(Time.get_ticks_usec()-start)
		verify("append %d" % i, current, original)
	report("Full page original", before)
	report("Full page retained", after)
	var full := marks.duplicate(true)
	marks.append({"face":"X","kind":"lift","position":-480,"line":47})
	compare("matching lift")
	marks.append({"face":"t","kind":"lift","position":-468,"line":47})
	compare("wrong face")
	marks.append({"face":"m","position":-480,"line":47})
	compare("replacement")
	marks[-1].face = "W"
	compare("same size edit")
	marks[-1].position = 630
	compare("new right boundary")
	marks[-1].position = -650
	compare("new left boundary")
	marks[-1].paper_skew = .017
	marks[-1].grip_dx = .003
	marks[-1].grip_feed = .005
	marks[-1].media_top = .16
	marks[-1].media_bottom = .74
	compare("fractional skew and ribbon")
	var lift := marks[-1].duplicate(true)
	lift.kind = "lift"
	marks.append(lift)
	compare("skewed lift")
	marks.assign(full)
	compare("rewind correction")
	for count in [full.size()-1, 1600, 128, 1, 0, 128, full.size()]:
		marks.assign(full.slice(0,count))
		compare("rewind/advance %d" % count)
	await test_replay(desk)
	compare("postcard",true)
	marks.resize(4)
	marks[0].position = -365
	marks[1].position = 365
	marks[2].line = -2
	marks[3].line = 22
	compare("clipped edges",true)
	marks[0].position = -999
	marks[1].position = 999
	compare("all outside",true)
	marks.assign(full.slice(0,12))
	compare("return to letter")
	current.tint_inferred(Color("#48738a"))
	original.tint_inferred(Color("#48738a"))
	compare("inferred tint")
	if render(current,marks):
		failed = true
		push_error("Unchanged marks invalidated the image")
	print("Compared ", comparisons, " RGBA images and origins")
	desk.queue_free()
	for i in 6: await process_frame
	if not failed: print("SERENA_INK_PARITY_OK")
	quit(int(failed))
