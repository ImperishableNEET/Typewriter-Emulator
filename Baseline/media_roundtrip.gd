extends SceneTree
## Run seed and reopen as separate Godot processes with the same isolated APPDATA.
const Slack := preload("res://machines/RibbonSlack.gd")
const CHECKPOINT := "user://media-roundtrip-test.json"
var failures := 0

func _initialize():
	call_deferred("run")

func check(value: bool, msg: String):
	if not value:
		failures += 1
		push_error(msg)

func ready_frames():
	for i in 4: await process_frame

func stages(desk, machine: String) -> Array:
	if machine == "hilda": return desk.machine.ribbon_pull.spans
	if machine == "godiva": return desk.machine.ribbon_rig.slack_spans
	var result := []
	for medium in ["ribbon","tape"]:
		for i in 5: result.append(desk.view.media_grab.spans["%s_span_%d"%[medium,i]].slack)
	return result

func loosen(desk, machine: String, i: int, length: float):
	var strip = stages(desk,machine)[i]
	strip.begin(.46,length)
	strip.drag(Vector3.UP*length*.32)
	match machine:
		"godiva":
			desk.machine.ribbon_rig.grab_span = i
			desk.machine.ribbon_rig.finish(false)
		"hilda":
			desk.machine.ribbon_pull.active_span = i
			desk.machine.ribbon_pull.finish(false)
		"serena":
			var rig = desk.view.media_grab
			rig.index = i % 5
			rig.medium = "ribbon" if i < 5 else "tape"
			rig.finish(false)

func capture(desk, machine: String) -> Dictionary:
	var saved := {"slack":Slack.pack(stages(desk,machine))}
	if machine == "serena":
		saved.advances = [desk.mechanism.print_count,desk.mechanism.correction_feed]
		saved.usage = desk.mechanism.media_inventory.snapshot().duplicate(true)
	else:
		saved.advances = [desk.writer.data.ribbon_pos,desk.writer.data.direction]
		saved.usage = desk.writer.data.wear.duplicate()
	return saved

func verify(a: Variant,b: Variant) -> bool:
	if a is Array and b is Array:
		if a.size()!=b.size(): return false
		for i in a.size():
			if not verify(a[i],b[i]): return false
		return true
	if a is Dictionary and b is Dictionary:
		if a.size()!=b.size(): return false
		for key in a:
			if not b.has(key) or not verify(a[key],b[key]): return false
		return true
	if typeof(a) in [TYPE_FLOAT,TYPE_INT] and typeof(b) in [TYPE_FLOAT,TYPE_INT]:
		return is_equal_approx(float(a),float(b))
	return a==b

func verify_slack_format():
	var strip := Slack.new()
	strip.begin(.55,.7)
	strip.drag(Vector3(.0,.1,.04))
	var held := Slack.pack([strip])
	check(strip.held and held.has("0"),"Autosave leaves a held grip intact")
	strip.finish(false)
	check(verify(Slack.pack([strip]), held),"Autosave models a released grip consistently")
	var restored := Slack.new()
	Slack.unpack([restored],held)
	check(not restored.held and verify(Slack.pack([restored]),held),"Reopening restores the loop without a held mouse")
	var invalid := held.duplicate(true)
	invalid["0"][2] = -0.1
	check(not Slack.valid_pack(invalid,1),"Negative loose length rejected")
	Slack.unpack([restored],invalid)
	check(verify(Slack.pack([restored]),held),"Invalid state cannot clear an existing bow")

func run():
	if OS.get_environment("MEDIA_PERSIST_QA")!="isolated":
		quit(2)
		return
	verify_slack_format()
	var fresh := OS.get_environment("MEDIA_PERSIST_PHASE")=="seed"
	var expected := {}
	if not fresh:
		var loaded = JSON.parse_string(FileAccess.get_file_as_string(CHECKPOINT))
		if not loaded is Dictionary:
			push_error("Missing prior-process checkpoint")
			quit(1)
			return
		expected=loaded
	change_scene_to_file("res://Desk.tscn")
	await ready_frames()
	for id in ["godiva","hilda","serena"]:
		var desk = current_scene
		if fresh:
			if id == "serena":
				desk.set_motor_power(true)
				for key in ["m","correct","m","w"]:
					desk.strike_key(key)
					desk.mechanism.tick(1.)
				desk.refresh_display()
				loosen(desk,id,2,2.)
				loosen(desk,id,7,1.6)
			else:
				desk.writer.data.direction = -1 if id=="hilda" else 1
				desk.writer.action("m",1000)
				loosen(desk,id,1 if id=="godiva" else 3,.3)
			expected[id] = capture(desk,id)
			check(not expected[id].slack.is_empty(), id+" has a physical bow")
			check(not expected[id].usage.is_empty(), id+" recorded a strike")
		else:
			check(verify(capture(desk,id),expected[id]), id+" restored its own spools, usage and slack in a new process")
		if id != "serena":
			desk.switch_machine("hilda" if id=="godiva" else "serena")
			await ready_frames()
	if fresh:
		var file := FileAccess.open(CHECKPOINT,FileAccess.WRITE)
		file.store_string(JSON.stringify(expected,"",true,true))
		file.close()
		if failures==0: print("MEDIA_SWITCH_SEED_OK")
		if failures:
			quit(1)
		else:
			current_scene.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	else:
		if failures==0: print("MEDIA_SWITCH_REOPEN_OK")
		quit(1 if failures else 0)
