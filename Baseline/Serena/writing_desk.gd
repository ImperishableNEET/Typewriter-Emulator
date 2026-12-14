extends SceneTree

const SCENE := preload("res://machines/serena/SerenaDesk.tscn")
const Session := preload("res://machines/serena/SerenaSession.gd")
const Ink := preload("res://machines/serena/SerenaInk.gd")
const Page := preload("res://machines/serena/SerenaPage.gd")
var failures := 0

func _initialize():
	call_deferred("verify")

func check(condition: bool, description: String):
	if not condition:
		failures += 1
		push_error(description)

func strike(desk, key: String):
	desk.strike_key(key)
	desk.mechanism.tick(1.0)

func verify():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated" or FileAccess.file_exists(Session.AUTOSAVE_PATH):
		push_error("Run this test with an empty isolated user directory")
		quit(1)
		return
	change_scene_to_packed(SCENE)
	await wait_for_scene()
	var desk = current_scene
	var machine = desk.mechanism
	desk.power_button.button_pressed = true
	for c in "cat":
		strike(desk, c)
	machine.set_line_spacing(1.5)
	strike(desk, "return")
	machine.pitch = 10
	strike(desk, "x")
	strike(desk, "correct")
	strike(desk, "x")
	strike(desk, "t")
	var reference := Page.render(desk.sheet, machine.impressions)
	var archived_mark: Dictionary = machine.impressions.front()
	var finished_usage: Dictionary = machine.media_inventory.snapshot()
	desk.finish_sheet()
	check(desk.archive.size() == 1 and desk.archive_index == 0 and not machine.paper_loaded,
		"Finish freezes one sheet and clears the platen")
	if failures > 0:
		quit(1)
		return
	check(Session.decode_page(desk.archive[0]).get_data() == reference.get_data(), "Archived pixels exactly match the mounted sheet")
	check(machine.media_inventory.snapshot() == finished_usage, "Finishing a sheet preserves the used-media ledger")
	machine.set_bail_open(true)
	desk.load_blank_sheet()
	machine.set_bail_open(false)
	strike(desk, "m")
	check(Session.decode_page(desk.archive[0]).get_data() == reference.get_data(), "A fresh draft leaves the archive intact")
	desk.switch_machine("hilda")
	await wait_for_scene()
	check(current_scene != desk, "Serena switches to Hilda")
	change_scene_to_packed(SCENE)
	await wait_for_scene()
	desk = current_scene
	machine = desk.mechanism
	check(machine.pitch == 10 and machine.line_spacing == 1.5 and machine.impressions.size() == 1 and
		machine.impressions[0].face == "m", "Switching away and back recovers the draft and controls")
	check(desk.power_button.button_pressed and desk.pitch_selector.selected == 1,
		"Restored controls display the saved power and pitch")
	check(desk.archive.size() == 1 and Session.decode_page(desk.archive[0]).get_data() == reference.get_data(),
		"Finished sheet pixels survive reopening the desk")
	check(machine.media_inventory.was_contacted("ribbon", int(archived_mark.media_step), int(archived_mark.media_track)),
		"The original ribbon address remains recoverable after archiving and reopening")
	desk.show_archive(0)
	desk.toggle_reader()
	check(desk.reader_window.visible and desk.document_reader.get_window() == desk.reader_window,
		"The reader moves into its own window")
	desk.reader_window.size = Vector2i(560, 420)
	var shift := InputEventKey.new()
	shift.keycode = KEY_SHIFT
	shift.pressed = true
	desk.reader_window.forward_key(shift)
	check(machine.shift_requested, "Detached reader forwards key input to the machine")
	desk.dock_reader()
	check(not desk.reader_window.visible and desk.document_reader.get_window() == root,
		"Docking restores the same reader")
	check(not machine.shift_requested, "Docking releases the forwarded Shift key")
	desk.document_action = "png"
	desk.document_file_selected("user://serena-proof.png")
	var png := Image.load_from_file("user://serena-proof.png")
	check(png != null and png.get_data() == reference.get_data(), "PNG exports the selected finished sheet")
	desk.document_action = "pdf"
	desk.document_file_selected("user://serena-proof.pdf")
	check(FileAccess.get_file_as_bytes("user://serena-proof.pdf").hex_encode().contains("/MediaBox [0 0 792 612]".to_utf8_buffer().hex_encode()),
		"PDF is exported as landscape Letter")
	desk.document_action = "save"
	desk.document_file_selected("user://manual.serena")
	strike(desk, "w")
	desk.document_action = "open"
	desk.document_file_selected("user://manual.serena")
	check(machine.impressions.size() == 1 and machine.impressions[0].face == "m",
		"Opening an explicit session restores the saved impressions")
	desk.save_draft()
	var main := ProjectSettings.globalize_path(Session.AUTOSAVE_PATH)
	var backup := main + ".bak"
	DirAccess.copy_absolute(main, backup)
	var recovery := FileAccess.get_file_as_bytes(backup)
	var broken := FileAccess.open(main, FileAccess.WRITE)
	broken.store_string("{\"version\":1}")
	broken.close()
	change_scene_to_packed(SCENE)
	await wait_for_scene()
	desk = current_scene
	check(desk.preserve_recovery_backup and desk.mechanism.impressions.size() == 1,
		"An invalid primary recovers the backup")
	check(desk.save_draft() and FileAccess.get_file_as_bytes(backup) == recovery,
		"The first post-recovery autosave preserves the known-good backup")
	check_postcard(desk)
	if failures == 0:
		print("SERENA_WRITING_DESK_OK")
	desk.machine_audio.silence()
	await process_frame
	quit(1 if failures else 0)

func wait_for_scene():
	for frame in 4:
		await process_frame

func check_postcard(desk):
	var machine = desk.mechanism
	machine.set_bail_open(true)
	machine.set_paper_released(true)
	check(machine.remove_sheet(), "The draft can be removed before changing stock")
	desk.load_blank_sheet(true)
	check(desk.replace_sheet_dialog.visible, "Loading a postcard confirms replacement of the prior draft")
	desk.replace_sheet_dialog.confirmed.emit()
	desk.replace_sheet_dialog.hide()
	machine.set_paper_released(false)
	machine.set_bail_open(false)
	check(machine.postcard and desk.sheet.postcard and desk.view.postcard,
		"The mounted model and page reader agree on the postcard stock")
	machine.position = -360 - machine.column_step()
	strike(desk, "m")
	check(machine.impressions.is_empty(), "The desk's normal key entry records no ink on bare platen")
	strike(desk, "m")
	check(machine.impressions.size() == 1, "A strike across the card's left edge reaches the sheet")
	desk.refresh_display()
	var image := Page.render(desk.sheet, machine.impressions)
	check(image.get_size() == Ink.POSTCARD_BOUNDS.size, "The page renderer preserves six-by-four postcard dimensions")
	check(desk.save_draft(), "Postcard draft saves")
	var reopened := preload("res://machines/serena/SelectricCycle.gd").new()
	var pages: Array[String] = []
	check(Session.load_file(Session.AUTOSAVE_PATH, reopened, pages) and reopened.postcard and
		reopened.impressions == machine.impressions, "Reopen preserves postcard stock and the edge strike")
	desk.document_action = "pdf"
	desk.document_file_selected("user://serena-postcard.pdf")
	check(FileAccess.get_file_as_bytes("user://serena-postcard.pdf").hex_encode().contains(
		"/MediaBox [0 0 432 288]".to_utf8_buffer().hex_encode()), "PDF uses the six-by-four inch page box")
