extends SceneTree
## Run seed and reopen as separate Godot processes with the same isolated APPDATA.
const Slack := preload("res://machines/RibbonSlack.gd")
const SerenaPage := preload("res://machines/serena/SerenaPage.gd")
const Shelf := preload("res://machines/MachineShelf.gd")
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

func draft_hash(desk, machine: String) -> String:
	var image: Image
	if machine == "serena":
		image = SerenaPage.render(desk.sheet, desk.mechanism.impressions)
	else:
		image = desk.writer.export_image(false)
	return image.save_png_to_buffer().hex_encode().sha256_text()

func finished_hashes(desk, machine: String) -> Dictionary:
	var result := {}
	if machine == "serena":
		result[machine] = []
		for page in desk.archive:
			result[machine].append(str(page).sha256_text())
	else:
		for page in desk.writer.data.finished_pages:
			var owner: String = page.get("machine_id", "godiva")
			if not result.has(owner):
				result[owner] = []
			result[owner].append(str(page.impression_png).sha256_text())
	return result

func verify_manual_recovery(writer, id: String):
	var fixture := "user://recovery-%s.godiva" % id
	var backup := fixture + ".bak"
	if not writer.save_file(backup):
		check(false, id + " writes a recovery fixture")
		return
	var good_bytes := FileAccess.get_file_as_bytes(backup)
	var broken := FileAccess.open(fixture, FileAccess.WRITE)
	broken.store_string("incomplete autosave")
	broken.close()
	var saved_hash: String = writer.export_image(false).save_png_to_buffer().hex_encode().sha256_text()
	check(writer.load_autosave(fixture), id + " can recover from a bad primary")
	check(writer.export_image(false).save_png_to_buffer().hex_encode().sha256_text() == saved_hash,
		id + " backup restores the original draft pixels")
	check(writer.save_file(fixture), id + " writes the first autosave after recovery")
	check(FileAccess.get_file_as_bytes(backup) == good_bytes, id + " preserves the known-good backup")
	check(writer.load_file(fixture), id + " can reopen the repaired primary")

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
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await ready_frames()
	var order := ["godiva", "hilda", "serena"] if fresh else ["serena", "godiva", "hilda"]
	for index in order.size():
		var id: String = order[index]
		var desk = current_scene
		if desk == null or desk.scene_file_path != Shelf.scene_for(id):
			push_error("Expected %s after starting or switching desks" % id)
			quit(1)
			return
		if fresh:
			if id == "serena":
				desk.set_motor_power(true)
				for key in ["m","correct","m","w"]:
					desk.strike_key(key)
					desk.mechanism.tick(1.)
				desk.refresh_display()
				desk.finish_sheet()
				desk.mechanism.set_bail_open(true)
				desk.load_blank_sheet()
				desk.mechanism.set_bail_open(false)
				desk.strike_key("t")
				desk.mechanism.tick(1.0)
				desk.refresh_display()
				loosen(desk,id,2,2.)
				loosen(desk,id,7,1.6)
			else:
				desk.writer.data.direction = -1 if id=="hilda" else 1
				desk.writer.action("m",1000)
				if id == "hilda":
					desk.stack_sheet()
					desk.stack_sheet()
				else:
					check(desk.finish_page(), id + " finished its first sheet")
					desk.load_next_sheet()
				desk.writer.action("h" if id == "hilda" else "g", 1100)
				loosen(desk,id,1 if id=="godiva" else 3,.3)
			expected[id] = capture(desk,id)
			expected[id].draft = draft_hash(desk, id)
			var pages := finished_hashes(desk, id)
			check(pages.get(id, []).size() == 1, id + " has one finished page")
			expected[id].pages = pages.get(id, [])
			check(not expected[id].slack.is_empty(), id+" has a physical bow")
			check(not expected[id].usage.is_empty(), id+" recorded a strike")
		else:
			var restored := capture(desk, id)
			restored.draft = draft_hash(desk, id)
			var pages := finished_hashes(desk, id)
			restored.pages = pages.get(id, [])
			check(verify(restored, expected[id]), id + " restored its draft, finished page, and consumables in a new process")
			var owners := ["serena"] if id == "serena" else ["godiva", "hilda"]
			check(pages.size() == owners.size(), id + " has the expected page stack")
			for owner in owners:
				check(pages.get(owner, []) == expected[owner].pages, id + " shows the original " + owner + " finished page once")
			if id != "serena":
				verify_manual_recovery(desk.writer, id)
		if index + 1 < order.size():
			desk.switch_machine(order[index + 1])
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
