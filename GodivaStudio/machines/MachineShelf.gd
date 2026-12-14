extends RefCounted
## The desk keeps a mounted draft per machine. Finished sheets travel as frozen images.
const DESKS = {
	"godiva": ["Godiva · Hermes 3000", "res://Desk.tscn", "res://machines/godiva/Godiva.tres"],
	"hilda": ["Hilda · Olympia SM9 De Luxe", "res://machines/hilda/HildaDesk.tscn", "res://machines/hilda/Hilda.tres"],
}
const SERENA_SCENE := "res://machines/serena/SerenaDesk.tscn"
const STARTUP_PREFERENCES := "user://machine-shelf.cfg"

static func scene_for(id: String) -> String:
	if id == "serena":
		return SERENA_SCENE
	return DESKS[id][1] if DESKS.has(id) else ""

static func startup_scene() -> String:
	var preferences := ConfigFile.new()
	if preferences.load(STARTUP_PREFERENCES) == OK:
		var id = preferences.get_value("desk", "last_machine", "")
		if id is String and not scene_for(id).is_empty():
			return scene_for(id)
	return DESKS["godiva"][1]

static func open_desk(tree: SceneTree, target: String) -> Error:
	var path := scene_for(target)
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var result := tree.change_scene_to_file(path)
	if result == OK:
		var preferences := ConfigFile.new()
		preferences.set_value("desk", "last_machine", target)
		var saved := preferences.save(STARTUP_PREFERENCES)
		if saved != OK:
			push_warning("Could not remember the last selected typewriter: %s" % error_string(saved))
	return result

static func selector(parent:Control, active:String, change:Callable) -> MenuButton:
	var menu := MenuButton.new()
	menu.text = "Machines ▾"
	menu.tooltip_text = "Switch typewriters and keep each mounted draft"
	menu.focus_mode = Control.FOCUS_NONE
	parent.add_child(menu)
	var ids := DESKS.keys()
	for index in ids.size():
		menu.get_popup().add_radio_check_item(DESKS[ids[index]][0], index)
		menu.get_popup().set_item_checked(index, ids[index] == active)
	var preview_index := ids.size()
	menu.get_popup().add_radio_check_item("Serena · IBM Correcting Selectric II", preview_index)
	menu.get_popup().set_item_checked(preview_index, active == "serena")
	menu.get_popup().id_pressed.connect(func(index):
		var target: String = "serena" if index == preview_index else ids[index]
		if target != active: change.call(target))
	return menu

static func switch_to(desk:Control, writer, target:String) -> Error:
	if target != "serena" and not DESKS.has(target): return ERR_INVALID_PARAMETER
	if not writer.save_file(writer.machine_profile.autosave_path): return ERR_CANT_CREATE
	return open_desk(desk.get_tree(), target)

static func page_identity(page:Dictionary) -> String:
	if page.has("page_id"): return str(page.page_id)
	return "%s/%d/%s/%s" % [page.get("machine_id","godiva"), int(page.finished_at),
		page.impression_png.sha256_text(), page.carbon_png.sha256_text()]

static func collect_pages(writer):
	for id in DESKS:
		if id == writer.machine_profile.id: continue
		var peer = load(DESKS[id][2])
		if peer == null or not FileAccess.file_exists(peer.autosave_path): continue
		var saved = JSON.parse_string(FileAccess.get_file_as_string(peer.autosave_path))
		if not saved is Dictionary or saved.get("machine_id","godiva") != id: continue
		var pages = saved.get("finished_pages", [])
		if not pages is Array: continue
		var existing := {}
		for page in writer.data.finished_pages:
			var identity := page_identity(page)
			existing[identity] = existing.get(identity,0) + 1
		for page in pages:
			if not page is Dictionary or page.get("machine_id","godiva") != id: continue
			if not writer.valid_finished_page(page): continue
			var identity := page_identity(page)
			if existing.get(identity,0) > 0:
				existing[identity] -= 1
				continue
			page.machine_id = id
			writer.data.finished_pages.append(page)
