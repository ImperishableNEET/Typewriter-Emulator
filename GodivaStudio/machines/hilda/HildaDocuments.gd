extends Node
## Document actions for Hilda's desk and the sheet shown in either window.

const SheetWindow = preload("res://SheetWindow.gd")
const Publish = preload("res://Publish.gd")
const Shelf = preload("res://machines/MachineShelf.gd")
enum Action {LETTER, POSTCARD, OPEN, SAVE, SAVE_AS, PNG, PDF, INSERT_CARBON, VIEW_CARBON, POP_OUT}

var desk
var panel:Control
var menu:PopupMenu
var files := FileDialog.new()
var prompt := ConfirmationDialog.new()
var sheet_window:Window
var saved_path := ""
var file_action := Action.OPEN

func setup(host, header:Control, page_panel:Control):
	desk = host
	panel = page_panel
	desk.add_child(self)
	var button := MenuButton.new()
	button.text = "Document ▾"
	button.focus_mode = Control.FOCUS_NONE
	header.add_child(button)
	menu = button.get_popup()
	menu.add_item("Load letter   (Ctrl+N)", Action.LETTER)
	menu.add_item("Load postcard", Action.POSTCARD)
	menu.add_separator()
	menu.add_item("Open session…   (Ctrl+O)", Action.OPEN)
	menu.add_item("Save session   (Ctrl+S)", Action.SAVE)
	menu.add_item("Save session as…   (Ctrl+Shift+S)", Action.SAVE_AS)
	menu.add_separator()
	menu.add_item("Export PNG…", Action.PNG)
	menu.add_item("Print PDF…   (Ctrl+P)", Action.PDF)
	menu.add_separator()
	menu.add_check_item("Carbon behind sheet", Action.INSERT_CARBON)
	menu.add_check_item("View carbon copy", Action.VIEW_CARBON)
	menu.add_item("Pop out sheet", Action.POP_OUT)
	menu.id_pressed.connect(run)
	menu.about_to_popup.connect(sync)

	add_child(files)
	files.access = FileDialog.ACCESS_FILESYSTEM
	files.use_native_dialog = true
	files.file_selected.connect(file_chosen)
	add_child(prompt)
	sync()

func sync():
	if not menu: return
	var mounted:bool = desk.writer.data.sheet_loaded
	var archived:bool = desk.viewed_page >= 0
	menu.set_item_checked(menu.get_item_index(Action.INSERT_CARBON), desk.writer.data.carbon)
	menu.set_item_checked(menu.get_item_index(Action.VIEW_CARBON), desk.paper.carbon)
	menu.set_item_disabled(menu.get_item_index(Action.INSERT_CARBON), not mounted or archived)
	for id in [Action.PNG, Action.PDF, Action.VIEW_CARBON]:
		menu.set_item_disabled(menu.get_item_index(id), not (mounted or archived))
	var label := "Dock sheet" if sheet_window and sheet_window.visible else "Pop out sheet"
	menu.set_item_text(menu.get_item_index(Action.POP_OUT), label)

func shortcut(event:InputEventKey, code:int) -> bool:
	if not event.ctrl_pressed or event.alt_pressed or event.meta_pressed: return false
	var action:int = {KEY_N:Action.LETTER, KEY_O:Action.OPEN, KEY_S:Action.SAVE, KEY_P:Action.PDF}.get(code,-1)
	if action == -1: return false
	if event.shift_pressed and code == KEY_S: action = Action.SAVE_AS
	if event.pressed and not event.echo and can_forward(): run(action)
	return true

func run(action:int):
	if not can_forward(): return
	desk.stop_demo()
	match action:
		Action.LETTER, Action.POSTCARD:
			var stock := "Letter" if action == Action.LETTER else "Postcard"
			if desk.writer.data.sheet_loaded and not desk.writer.data.events.is_empty():
				confirm("Load " + stock.to_lower(), "Stack the mounted sheet and load a fresh %s?" % stock.to_lower(),
					func(): load_stock(stock))
			else: load_stock(stock)
		Action.OPEN, Action.SAVE_AS, Action.PNG, Action.PDF:
			if action in [Action.PNG, Action.PDF] and not (desk.writer.data.sheet_loaded or desk.viewed_page >= 0): return
			show_files(action)
		Action.SAVE:
			if saved_path.is_empty(): show_files(Action.SAVE_AS)
			else: write_session(saved_path)
		Action.INSERT_CARBON:
			if not desk.writer.data.sheet_loaded or desk.viewed_page >= 0: return
			desk.writer.data.carbon = not desk.writer.data.carbon
			desk.save_timer.start()
			sync()
		Action.VIEW_CARBON:
			set_carbon_view(not desk.paper.carbon)
			desk.browse(desk.viewed_page)
			sync()
		Action.POP_OUT:
			toggle_window()

func confirm(title:String, message:String, approve:Callable):
	prompt.title = title
	prompt.dialog_text = message
	for connection in prompt.confirmed.get_connections():
		prompt.confirmed.disconnect(connection.callable)
	prompt.confirmed.connect(approve, CONNECT_ONE_SHOT)
	prompt.popup_centered()

func load_stock(stock:String):
	release_inputs()
	desk.machine.flush()
	if desk.writer.data.sheet_loaded and not desk.writer.data.events.is_empty():
		if not desk.writer.finish_page():
			notice("Could not stack the mounted sheet")
			return
	desk.writer.new_stock(stock)
	set_carbon_view(false)
	desk.browse(-1)
	desk.save_draft()
	notice("Fresh %s loaded" % stock.to_lower())

func show_files(action:int):
	release_inputs()
	file_action = action
	var opening := action == Action.OPEN
	var session_ext:String = desk.machine_profile.document_extension
	var extension:String = {Action.PNG:"png", Action.PDF:"pdf"}.get(action,session_ext)
	files.title = {Action.OPEN:"Open Hilda session",Action.SAVE_AS:"Save Hilda session as",
		Action.PNG:"Export PNG",Action.PDF:"Print PDF"}[action]
	files.file_mode = FileDialog.FILE_MODE_OPEN_FILE if opening else FileDialog.FILE_MODE_SAVE_FILE
	files.filters = PackedStringArray(["*.%s ; %s" % [extension,files.title]])
	files.current_dir = saved_path.get_base_dir() if not saved_path.is_empty() else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	files.current_file = "" if opening else "Hilda - %s.%s" % [Time.get_date_string_from_system(),extension]
	files.popup_centered_ratio(0.73)

func file_chosen(path:String):
	if file_action == Action.OPEN:
		if not desk.writer.data.events.is_empty() or not desk.writer.data.finished_pages.is_empty():
			confirm("Open Hilda session", "Replace the current draft and finished stack with the selected session?",
				func(): open_session(path))
		else: open_session(path)
		return
	if file_action == Action.SAVE_AS:
		write_session(with_extension(path, desk.machine_profile.document_extension))
		return
	desk.machine.flush()
	var archived:bool = desk.viewed_page >= 0
	if not archived and not desk.writer.data.sheet_loaded: return
	var image:Image = desk.writer.finished_image(desk.viewed_page, desk.paper.carbon) if archived else desk.writer.export_image(desk.paper.carbon)
	var ok := false
	if file_action == Action.PNG:
		path = with_extension(path,"png")
		ok = image != null and image.save_png(path) == OK
	elif file_action == Action.PDF:
		path = with_extension(path,"pdf")
		var stock:String = desk.writer.data.finished_pages[desk.viewed_page].paper if archived else desk.writer.data.paper
		ok = image != null and Publish.pdf(path,image,stock == "Postcard")
	notice("Saved " + path.get_file() if ok else "Could not export the sheet")

func with_extension(path:String, extension:String) -> String:
	return path if path.get_extension().to_lower() == extension else path + "." + extension

func open_session(path:String):
	release_inputs()
	desk.machine.flush()
	if not desk.writer.load_file(path):
		notice("Could not open a Hilda session from this file")
		return
	saved_path = path
	Shelf.collect_pages(desk.writer)
	set_carbon_view(false)
	desk.browse(-1 if desk.writer.data.sheet_loaded else desk.writer.data.finished_pages.size()-1)
	desk.save_draft()
	notice("Opened " + path.get_file())

func write_session(path:String):
	desk.machine.flush()
	if desk.writer.save_file(path):
		saved_path = path
		notice("Saved " + path.get_file())
	else: notice("Could not save the session")

func toggle_window():
	if sheet_window and sheet_window.visible:
		dock_window()
		return
	release_inputs()
	if not sheet_window:
		sheet_window = SheetWindow.new()
		sheet_window.initialize(desk,panel,Color("#202b2c"),dock_window,can_forward,release_inputs)
	sheet_window.open(panel)
	sync()

func dock_window():
	if not sheet_window or not sheet_window.visible: return
	sheet_window.close_to_dock(panel)
	sync()

func can_forward() -> bool:
	return not (files.visible or prompt.visible)

func release_inputs():
	if not is_instance_valid(desk.machine): return
	desk.release_inputs()

func set_carbon_view(enabled:bool):
	desk.paper.carbon = enabled
	desk.reading_line.carbon_view = enabled

func notice(message:String):
	desk.writer.message = message
	desk.refresh()
