extends SceneTree
var failed := false
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	if not ok:
		failed = true
		push_error(label)

func run():
	if OS.get_environment("HILDA_QA") != "isolated" or FileAccess.file_exists("user://wooting.cfg"):
		quit(2)
		return
	root.size = Vector2i(1344,824)
	for hilda in [false,true]:
		change_scene_to_file("res://machines/hilda/HildaDesk.tscn" if hilda else "res://Desk.tscn")
		for i in 5: await process_frame
		var desk = current_scene
		var toggle = desk.analog_control
		check(toggle.is_visible_in_tree() and toggle.get_global_rect().end.x <= root.size.x,"Toolbar visibility")
		check(toggle.button_pressed == hilda,"Shared preference")
		if not hilda:
			toggle.button_pressed = true
			check(toggle.settings_toggle.button_pressed,"Settings sync")
			toggle.preferences.set_value("input","curve",[8.,20.,45.,90.])
			toggle.preferences.save("user://wooting.cfg")
		else:
			check(desk.wooting.anchors == [8.,20.,45.,90.],"Shared curve")
		for i in 12: await process_frame
		print("Reader ",desk.wooting.status," ",toggle.get_global_rect())
		# Stop the helper before supplying deterministic samples to both layouts.
		desk.wooting.stop()
		desk.wooting.connected = true
		for physical in [false,true]:
			desk.writer.reset()
			desk.writer.data.physical = physical
			var key := InputEventKey.new()
			key.keycode = KEY_L
			key.physical_keycode = KEY_L
			key.unicode = 108
			key.pressed = true
			for speed in [8.,90.]:
				var stamp := Time.get_unix_time_from_system()*1000.
				if speed == 8.: desk.wooting.samples.append([15,stamp,speed])
				root.push_input(key)
				if speed == 90.: desk.wooting.samples.append([15,stamp,speed])
				for i in 12: await process_frame
				if hilda: desk.machine.flush()
			var events: Array = desk.writer.data.events
			check(events.size()==2,"One impression per key")
			if events.size()==2:
				check(events[0].get("downstroke_speed")==8. and events[1].get("downstroke_speed")==90.,"Matched speed")
				check(events[0].power < events[1].power and events[0].alpha < events[1].alpha,"Touch affects ink")
				check(desk.writer.export_image(false,1).get_data()==desk.writer.raster.get_data(),"Replay")
		if hilda:
			toggle.settings_toggle.button_pressed = false
			check(not toggle.button_pressed and not desk.wooting.connected,"Disable")
			root.push_input(key_for_l())
			desk.machine.flush()
			check(not desk.writer.data.events.back().has("downstroke_speed"),"Fallback")
		if DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_environment("SHOTS")+("/hilda.png" if hilda else "/godiva.png"))
		# Give the audio mixer time to release the last strike before freeing
		# the desk. A headless frame can finish before the next audio mix.
		var audio = desk.strike_audio if hilda else desk.mechanism_audio
		audio.stop_all()
		await create_timer(0.15).timeout
	current_scene.queue_free()
	for i in 8: await process_frame
	if not failed: print("MANUAL_TOUCH_OK")
	quit(int(failed))

func key_for_l() -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = KEY_L
	event.physical_keycode = KEY_L
	event.unicode = 108
	event.pressed = true
	return event
