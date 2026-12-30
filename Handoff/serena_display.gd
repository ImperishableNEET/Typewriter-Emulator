extends SceneTree
## Graphical run with --fixed-fps 60, a fresh APPDATA and SERENA_TEST_PROFILE=isolated.
## Seed the sheet only. The measured letters go through Serena's powered cycle.
func _initialize():
	call_deferred("run")

func report(label: String, times: Array):
	times.sort()
	print(label, " median_us=", times[times.size()/2], " p95_us=", times[ceili(times.size()*.95)-1])

func run():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		quit(2)
		return
	root.size = Vector2i(1440,900)
	change_scene_to_file("res://machines/serena/SerenaDesk.tscn")
	for i in 6: await process_frame
	var desk = current_scene
	var machine = desk.mechanism
	desk.set_process(false)
	desk.set_motor_power(true)
	machine.tick(1.)
	machine.pitch = 10
	var text := "The quick brown fox jumps over the lazy dog. "
	for row in 48:
		for col in (56 if row==47 else 80):
			var face := text[(row+col)%text.length()]
			if face != " ":
				machine.impressions.append({"face":face,"position":-480+col*12,"line":row})
	machine.line = 47.
	desk.locate(192)
	machine.tick(1.)
	desk.refresh_display()
	for i in 6: await process_frame
	var contact_frames := []
	var strike_times := []
	var updated := 0
	for letter in "abcdefghijklmnopqrstuvwx":
		var count: int = machine.impressions.size()
		var start := Time.get_ticks_usec()
		desk.strike_key(letter)
		var seen := false
		for step in 24:
			var frame := Time.get_ticks_usec()
			desk._process(1./60.)
			await process_frame
			await RenderingServer.frame_post_draw
			if not seen and machine.impressions.size() == count+1:
				seen = true
				contact_frames.append(Time.get_ticks_usec()-frame)
				strike_times.append(Time.get_ticks_usec()-start)
				var reader = desk.sheet.display_ink() if desk.sheet.has_method("display_ink") else desk.sheet.paper_ink
				if reader.history.size()==count+1: updated+=1
			if seen and not machine.has_pending_motion(): break
		if not seen:
			push_error("No contact for "+letter)
			quit(1)
			return
	print("Impressions ",machine.impressions.size()," reader updated at contact ",updated)
	report("Contact frame",contact_frames)
	report("Key to frame",strike_times)
	var dir := OS.get_environment("SHOTS")
	if not dir.is_empty():
		root.get_texture().get_image().save_png(dir+"/page.png")
		desk.view.paper_ink.texture.get_image().save_png(dir+"/ink.png")
		var reader = desk.sheet.display_ink() if desk.sheet.has_method("display_ink") else desk.sheet.paper_ink
		reader.texture.get_image().save_png(dir+"/reader.png")
	desk.set_motor_power(false)
	desk.queue_free()
	for i in 12: await process_frame
	print("SERENA_DISPLAY_OK")
	quit()
