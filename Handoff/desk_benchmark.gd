extends SceneTree
# Run with --fixed-fps 60 in a fresh Windows profile. Times are wall-clock microseconds.
const DESKS = {
	"Godiva": "res://Desk.tscn",
	"Hilda": "res://machines/hilda/HildaDesk.tscn",
	"Serena": "res://machines/serena/SerenaDesk.tscn"
}

func _initialize():
	call_deferred("run")

func run():
	if OS.get_environment("HILDA_QA") != "isolated" or OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	root.size = Vector2i(1440,900)
	for name in DESKS:
		change_scene_to_file(DESKS[name])
		for i in 30:
			await process_frame
		var desk = current_scene
		if name == "Serena":
			desk.set_motor_power(true)
		for phase in ["idle","typing","return"]:
			var frames = []
			var dispatch = []
			for i in 120:
				var start = Time.get_ticks_usec()
				if (phase == "typing" and i % 8 == 0) or (phase == "return" and i == 0):
					var key = "h" if phase == "typing" else "\n"
					match name:
						"Godiva": desk.type_char(key)
						"Hilda": desk.type_character(key)
						"Serena": desk.strike_key("return" if key == "\n" else key)
					dispatch.append(Time.get_ticks_usec() - start)
				await process_frame
				frames.append(Time.get_ticks_usec() - start)
			frames.sort()
			dispatch.sort()
			print("BENCH ",name," ",phase," frame_us median=",frames[60]," p95=",frames[113]," dispatch_us median=",dispatch[dispatch.size()/2] if dispatch else 0)
	quit()
