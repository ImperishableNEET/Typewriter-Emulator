extends SceneTree

const Desk := preload("res://machines/serena/SerenaDesk.tscn")
var desk
var failures := 0

func _initialize():
	call_deferred("verify")

func check(condition: bool, description: String):
	if not condition:
		failures += 1
		push_error(description)

func settle():
	desk.mechanism.tick(1.0)
	desk.view.advance_service(1.0, desk.mechanism.motor.speed)
	desk.refresh_display()

func service(id: String) -> bool:
	var state = desk.view.service
	var previous: bool = state.cover_open if id == "cover" else state.away.has(id)
	var popup: PopupMenu = desk.service_menu.get_popup()
	popup.about_to_popup.emit()
	var index := popup.get_item_index(state.SERVICE_ORDER.find(id))
	check(index >= 0 and popup.get_item_text(index) == state.action_label(id), "Menu offers " + id)
	popup.id_pressed.emit(popup.get_item_id(index))
	settle()
	var current: bool = state.cover_open if id == "cover" else state.away.has(id)
	return previous != current

func verify():
	if OS.get_environment("SERENA_TEST_PROFILE") != "isolated":
		push_error("Run this test with an isolated user directory")
		quit(1)
		return
	desk = Desk.instantiate()
	root.add_child(desk)
	set_current_scene(desk)
	desk.set_process(false)
	var view = desk.view
	var machine = desk.mechanism
	desk.locate(0)
	desk.refresh_display()
	var names := ["Cover", "RibbonCassette", "CorrectionSupply", "CorrectionTakeup",
		"TypeElement", "PlatenFeed", "BottomPan", "CaseShell", "MotorPulley", "ClutchPulley",
		"PlatenLatchLeft", "PlatenLatchRight"]
	check(view.parts.has_all(names), "All service assemblies and drive parts are present")
	if failures:
		quit(1)
		return
	var mounted := {}
	for id in names:
		mounted[id] = view.parts[id].global_transform
	desk.power_button.button_pressed = true
	check(not service("element"), "Running machine blocks disassembly")
	desk.mechanism.tick(0.075)
	view.advance_service(0.075, desk.mechanism.motor.speed)
	desk.refresh_display()
	check(view.motor_angle > 0.0, "Powered pulley drive runs at idle")
	desk.engage_shift_lock()
	machine.tick(1.0)
	desk.power_button.button_pressed = false
	settle()
	check(not service("element"), "Element removal requires lowercase home")
	desk.power_button.button_pressed = true
	desk.set_shift_input(KEY_LOCATION_LEFT, true)
	desk.set_shift_input(KEY_LOCATION_LEFT, false)
	machine.tick(1.0)
	desk.power_button.button_pressed = false
	settle()
	check(service("cover") and not service("cassette"), "Closed cover blocks access")
	check(service("cover") and not service("supply"), "Cassette covers correction spools in this bench")
	check(service("cassette") and service("supply") and service("takeup"), "Spools lift independently")
	check(not service("cassette"), "Cassette cannot refit before the spools")
	check(service("element"), "Element lifts independently of the rotate joint")
	var parked: Vector3 = view.parts.TypeElement.global_position
	desk.locate(400)
	desk.refresh_display()
	check(view.parts.TypeElement.global_position.is_equal_approx(parked), "Diagnostic relocation cannot drag a parked element")
	desk.power_button.button_pressed = true
	check(not machine.powered, "A parked part blocks power-up")
	check(not service("platen"), "Mounted sheet blocks platen removal")
	desk.bail_control.button_pressed = true
	desk.paper_release_control.button_pressed = true
	desk.change_sheet()
	check(not service("platen"), "Paper table must clear the platen")
	machine.set_margin("left", -20)
	check(not service("paper_table"), "A margin stop near the carrier blocks cabinet preparation")
	machine.set_margin("left", machine.MIN_POSITION)
	check(service("paper_table") and service("platen"), "Paper table and platen clear in sequence")
	check((view.parts.IndexRatchet.global_position - view.parts.PlatenFeed.global_position).length() < 0.01,
		"Ratchet travels on the same axis as the raised platen")
	check(not service("case") and not service("bottom"), "Cabinet releases and inspection-pan interlock hold")
	check(service("case_right_release") and not service("pointer_lift"), "Both cabinet releases are required")
	check(service("case_left_release") and service("pointer_lift") and service("margin_left_lift"),
		"Pointer and left margin lever lift separately")
	check(not service("case") and service("margin_right_lift") and service("case"),
		"Both margin levers and pointer clear the top and center cover")
	check(not service("platen") and not service("bottom_release"), "Rear grille must lift before lower service")
	check(service("grille") and service("platen") and service("bottom_release") and service("chassis_tilt"),
		"Grille lifts, platen reseats, bottom releases and chassis tilts")
	check(not service("platen") and not service("bottom_release") and not service("cover"),
		"Raised chassis blocks platen removal, relatching the pan and closing the cover")
	check(service("chassis_tilt") and service("bottom_release") and service("platen"),
		"Chassis lowers, pan secures and platen lifts")
	check(not service("case") and service("grille") and service("case"), "Grille seats before cabinet")
	check(service("pointer_lift") and service("margin_left_lift") and service("margin_right_lift"),
		"Pointer and both margin levers lower individually")
	check(service("case_left_release") and service("case_right_release") and service("platen") and service("paper_table"),
		"Cabinet secures and platen and table return")
	check(service("bottom") and not service("paper_table") and service("bottom"),
		"Separate underside inspection preserves the lower-cover interlock")
	check(service("takeup") and service("supply") and service("cassette") and service("element"),
		"All operator-changeable parts refit")
	for id in ["Cover", "RibbonCassette", "CorrectionSupply", "CorrectionTakeup", "TypeElement", "PlatenFeed", "BottomPan", "CaseShell"]:
		var node: Node3D = view.parts[id]
		check(node.global_transform.is_equal_approx(mounted[id]), id + " returns to its registered pose")
	desk.change_sheet()
	desk.bail_control.button_pressed = false
	desk.paper_release_control.button_pressed = false
	desk.power_button.button_pressed = true
	desk.strike_key("m")
	machine.tick(1.0)
	check(machine.impressions.size() == 1 and machine.impressions[0].face == "m", "Reassembled machine prints normally")
	var file := "user://service-proof-%d.serena" % OS.get_process_id()
	desk.document_action = "save"
	desk.document_file_selected(file)
	desk.power_button.button_pressed = false
	settle()
	check(service("element"), "Park the element before reopening a powered session")
	desk.document_action = "open"
	desk.document_file_selected(file)
	desk.refresh_display()
	check(view.service.away.is_empty() and machine.powered and
		view.parts.TypeElement.position.is_equal_approx(view.rest.TypeElement.origin),
		"Session restore reassembles the machine before restoring power")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	desk.machine_audio.silence()
	if failures == 0:
		print("SERENA_SERVICE_OK")
	quit(1 if failures else 0)
