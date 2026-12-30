extends SubViewportContainer
const Lens = preload("res://machines/ReadingLens.gd")

signal model_key_depth(key: String, depth: float)
signal model_margin_moved(side: String, distance_cm: float)
signal model_margin_finished(cancelled: bool)

const Cycle := preload("res://machines/serena/SelectricCycle.gd")
const CabinetPose := preload("res://machines/serena/SerenaCabinetPose.gd")
const Overview := preload("res://machines/serena/SerenaOverview.gd")
const DETENT_VIEW := 18
const DETENT_LAYER := 9
const BACKSPACE_VIEW := 20
const BACKSPACE_LAYER := 11
var backspace_hardware := preload("res://machines/serena/SerenaBackspaceHardware.gd").new()
var tab_hardware := preload("res://machines/serena/SerenaTabHardware.gd").new()
var space_hardware := preload("res://machines/serena/SerenaSpaceHardware.gd").new()
const RIBBON_VIEW := 19
const RIBBON_LAYER := 10
var ribbon_hardware := preload("res://machines/serena/SerenaRibbonHardware.gd").new()
var detent_hardware := preload("res://machines/serena/SerenaDetentHardware.gd").new()
const SerenaCopy := preload("res://machines/serena/SerenaCopyControl.gd")
const SerenaImpression := preload("res://machines/serena/SerenaImpressionControl.gd")
const MODEL := "res://machines/serena/serena.glb"
const MM_PER_UNIT := 25.4 / 120.0
const PLATEN_CENTER := Vector3(0.0, 13.75, -8.70)
const SHEET_RADIUS := 1.878
const PRINT_ANGLE := -0.1015
const PAPER_BOTTOM := -0.64
const PAPER_RELEASE := 0.85
const INITIAL_PAPER_TOP := 1.20
const PLATEN_DEGREES_PER_LINE := 360.0 * 2.0 / 54.0
const Ink := preload("res://machines/serena/SerenaInk.gd")
const Service := preload("res://machines/serena/SerenaService.gd")
const Pointer := preload("res://machines/serena/SerenaPointer.gd")
const CM_PER_PIXEL := MM_PER_UNIT / 10.0 / Ink.PIXELS_PER_UNIT
const STOCK_WIDTH := 11.0 * 2.54
const STOCK_HEIGHT := 8.5 * 2.54
const STAGED_PAPER := Vector3(-42.5, 0.15, -1.0)

var camera := Camera3D.new()
var clutch_labels := preload("res://machines/serena/SerenaClutchLabels.gd").new()
var parts: Dictionary
var rest: Dictionary
var camera_mode := 0
var overview_labels_enabled := true
var camera_orbit := Vector2.ZERO
var camera_pan := Vector3.ZERO
var camera_zoom := 1.0
var reading_offset := Vector2.ZERO
var framed_mode := -1
var camera_distance := 1.0
var camera_base_elevation := 0.0
var free_camera_frame := {"orbit": Vector2.ZERO, "pan": Vector3.ZERO, "zoom": 1.0, "lens": Vector2.ZERO}
var calibration: Dictionary
var model_available := false
var sheet_node := Node3D.new()
var platen_paper := MeshInstance3D.new()
var platen_ink := MeshInstance3D.new()
var loose_stock := MeshInstance3D.new()
var loose_material := StandardMaterial3D.new()
var skip_sheet_animation := false
var sheet_transition: Tween
var departing_sheet: Node3D
var ink_material := StandardMaterial3D.new()
var paper_ink := Ink.new()
var paper_flex := preload("res://machines/serena/SerenaPaperFlex.gd").new()
var specimen: Texture2D
var active_line := 0.0
var paper_offset := 0.0
var paper_skew := 0.0
var paper_loaded := true
var postcard := false
var platen_turn := 0.0
var bail_roller_turn := 0.0
var feed_roller_turn := 0.0
var source_baseline := 37.0
var set_stops: Array = []
var selector_case: Array[Node3D] = []
var selector_case_visible := true
var selector_occluders: Array[Node3D] = []
var selector_occluders_visible := true
var tape_occluders: Array[Node3D] = []
var tapes_highlighted := false
var tape_service := preload("res://machines/serena/SerenaTapeService.gd").new()
var consumables_hidden := false
var impression_cutaway := false
var tape_materials := {}
const PRINT_KEY_ORDER := "1234567890-=qwertyuiop[asdfghjkl;'zxcvbnm,./"
var posed_print_keys: Array = []
var overview_keys := Overview.new()
var service := Service.new()
var pointer := Pointer.new()
var service_grab
var service_handles: Dictionary = {}
var leader_span := MeshInstance3D.new()
var seat_guide := MeshInstance3D.new()
var seat_guide_material := StandardMaterial3D.new()
var drive_belt := preload("res://machines/serena/SerenaDriveBelt.gd").new()
var motor_angle := 0.0
var motor_rate := 0.0
var media_inventory
var media_grab := preload("res://machines/serena/SerenaMediaGrab.gd").new()
var consumable_spans := {}
var consumable_materials := {}
const SELECTOR_LATCHES := {"t1": "T1", "t2": "T2", "r2a": "R2A", "r1": "R1", "r2": "R2", "neg5": "Neg5"}
const ROTATE_PULLEY_STEP_CM := 0.13

func setup(config: Dictionary, atlas: Texture2D, keyboard: Dictionary = {}):
	paper_flex.setup(self)
	media_grab.setup(self)
	calibration = config
	specimen = atlas
	stretch = true
	mouse_filter = MOUSE_FILTER_STOP
	var viewport := SubViewport.new()
	viewport.transparent_bg = false
	viewport.own_world_3d = true
	viewport.audio_listener_enable_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	add_child(viewport)
	viewport.add_child(clutch_labels)
	clutch_labels.camera = camera
	clutch_labels.parts = parts
	clutch_labels.hide()
	var stage := Node3D.new()
	viewport.add_child(stage)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#253339")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#c2d6e4")
	world.environment.ambient_light_energy = 0.78
	stage.add_child(world)
	stage.add_child(camera)
	camera.current = true
	camera.fov = 40
	camera.near = 0.12
	camera.far = 500
	add_light(stage, Vector3(-48, -32, 0), Color("#fff1db"), 1.55)
	add_light(stage, Vector3(-30, 145, 0), Color("#d9edff"), 0.65)
	if ResourceLoader.exists(MODEL):
		var mesh: Node3D = load(MODEL).instantiate()
		stage.add_child(mesh)
		for id in ["Carrier", "Cover", "Rocker", "Tilt", "Rotate", "RibbonLift", "CorrectionLift",
				"TiltDetent", "RotateDetent", "Contact", "CycleShaft", "CorrectionKey",
				"BackspaceKey", "CorrectionInterposer", "CorrectionLatch", "CorrectionTakeup", "CorrectionSupply",
				"ReturnKey", "IndexKey", "ReturnClutch", "IndexPawl", "PlatenFeed",
				"ReturnCam", "ReturnFollower", "ReturnWinding", "ReturnShoe", "ReturnLatch", "ReturnPinion", "ReturnKeeper", "ReturnLink", "ReturnOverbank",
				"EscapeRack", "EscapeTorque", "EscapeCam", "EscapeFollower", "EscapeTrigger", "EscapeLink", "EscapeRun", "EscapePulley", "EscapeGuide",
				"ReturnEscapementPawl", "ReturnDrum", "ReturnPulleyFront", "ReturnPulleyRear", "ReturnCordRun",
				"TabKey", "ExpressKey", "MarginReleaseKey", "TabRocker", "SpaceKey", "PitchSelector",
				"MarginRack", "LeftMarginStop", "RightMarginStop", "TabRack", "TabLever",
				"ExpressBellcrank", "LineLock", "BellHammer", "PaperBail", "PaperRelease",
				"BailRollerLeft", "BailRollerRight", "LineSpacingSelector", "VariableKnob",
				"IndexRatchet", "HalfBackspace", "LineFinder", "FeedRollRelease", "FeedRollFront", "FeedRollRear", "PaperDeflector", "CorrectingCardholder"]:
			var part := mesh.find_child("Serena" + id, true, false) as Node3D
			if part:
				parts[id] = part
				rest[id] = part.transform
		for blade in mesh.find_children("SerenaTabBlade*", "Node3D", true, false):
			var id := str(blade.name).trim_prefix("Serena")
			parts[id] = blade
			rest[id] = blade.transform
		bind_selector(mesh)
		if parts.has("TypeElement"): preload("res://machines/serena/SerenaIndex.gd").mark(parts.TypeElement)
		detent_hardware.setup(self)
		ribbon_hardware.setup(self)
		backspace_hardware.setup(self)
		space_hardware.setup(self)
		tab_hardware.setup(self)
		drive_belt.setup(parts)
		overview_keys.prepare(self, keyboard)
		for id in ["MotorClutchHub", "MotorClutchRatchet"]:
			include_in_inspection(parts.get(id), 3)
		# The clutch inspection camera sees the drive and its keyboard release
		# across the frame. The normal camera still sees every model surface.
		for id in ["HandCycleWheel", "CycleShaft", "ClutchPulley", "CycleClutchSleeve",
				"CycleClutchLatch", "CycleClutchLink", "CycleLatchBracket", "CycleLatchPawl",
				"CycleReleaseSpring", "CycleCheckPawl", "ClutchLockout", "LockoutInterposer",
				"CompensatorBalls", "SelectorKeylever", "SelectorInterposer", "SelectorBailCommon",
				"PrintKey_%02d" % PRINT_KEY_ORDER.find("m")]:
			var assembly := mesh.find_child("Serena" + id, true, false)
			include_in_inspection(assembly, 2)
		for assembly in mesh.find_children("SerenaEscape*", "Node3D", true, false):
			include_in_inspection(assembly, 5)
		for id in ["ReturnEscapementPawl", "ReturnDrum", "ReturnCordRun"]:
			include_in_inspection(parts.get(id), 5)
		for assembly in mesh.find_children("SerenaReturn*", "Node3D", true, false):
			include_in_inspection(assembly, 4)
		for id in ["OperationalShaft", "MarginRack", "LineLock", "ExpressBellcrank", "IndexPawl", "IndexRatchet"]:
			include_in_inspection(parts.get(id), 4)
		pointer.setup(self, camera, viewport)
		register_pointer_targets(mesh)
		tape_service.setup(self, stage)
		build_consumable_routes(stage)
		build_service_handles(stage)
		model_available = parts.has_all(["Carrier", "Rocker", "Tilt", "Rotate", "RibbonLift"])
		rotate_part("Cover", Vector3.RIGHT, -69.0)
		parts.ChassisFrame.add_child(sheet_node)
		build_platen_sheet(sheet_node)
		pointer.add_target("sheet", platen_paper, true)
		build_loose_stock(stage)
		sheet_node.add_child(platen_ink)
		pointer.add_blocker(platen_paper, true)
		ink_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ink_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		ink_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		platen_ink.material_override = ink_material
	set_pose({"position": -600, "rocker": 0.0, "tilt": 0.0, "rotate": 0.0,
		"ribbon": 0.0, "detent": 0.0})

func include_in_inspection(assembly: Node3D, layer: int) -> void:
	if not assembly:
		return
	if assembly is MeshInstance3D:
		assembly.set_layer_mask_value(layer, true)
	for surface in assembly.find_children("*", "MeshInstance3D", true, false):
		surface.set_layer_mask_value(layer, true)

func register_pointer_targets(model: Node3D) -> void:
	for index in PRINT_KEY_ORDER.length():
		pointer.add_target(PRINT_KEY_ORDER[index], parts.get("PrintKey_%02d" % index))
	for pair in [["left_shift", "LeftShiftKey"], ["right_shift", "RightShiftKey"],
			["shift_lock", "LockKey"], ["space", "SpaceKey"], ["tab", "TabKey"],
			["tab_rocker", "TabRocker"], ["backspace", "BackspaceKey"], ["correct", "CorrectionKey"],
			["return", "ReturnKey"], ["index", "IndexKey"], ["exp", "ExpressKey"],
			["margin_release", "MarginReleaseKey"], ["left_margin", "LeftMarginStop"],
			["right_margin", "RightMarginStop"], ["power_rocker", "PowerSwitch"]]:
		pointer.add_target(pair[0], parts.get(pair[1]))
	for pair in [["copy_setting", "CopyGrip"],
			["impression_setting", "ImpressionGrip"], ["cover", "Cover"], ["bail", "PaperBail"], ["paper_release", "PaperRelease"],
			["pitch", "PitchSelector"], ["spacing", "LineSpacingSelector"], ["line_finder", "LineFinder"], ["half_backspace", "HalfBackspace"],
			["left_roller", "BailRollerLeft"], ["right_roller", "BailRollerRight"],
			["left_knob", "VariableKnob"], ["right_knob", "RightPlatenKnob"]]:
		if pair[0] == "bail":
			for name in ["Paper bail rod", "Paper bail support arm*"]:
				for node in parts.PaperBail.find_children(name, "MeshInstance3D", true, false):
					pointer.add_target("bail", node)
		else:
			pointer.add_target(pair[0], parts.get(pair[1]))
	for pair in [["element", "TypeElement"], ["element_latch", "ElementReleaseTab"],
			["cassette", "RibbonCassette"], ["supply", "CorrectionSupply"], ["takeup", "CorrectionTakeup"],
			["ribbon_lever", "RibbonLoadLever"], ["tape_lever", "TapeLoadLever"],
			["platen", "Platen"], ["deflector", "PaperDeflector"], ["cardholder", "CorrectingCardholder"],
			["front_roll", "FeedRollFront"], ["rear_roll", "FeedRollRear"], ["case", "CaseShell"], ["bottom", "BottomPan"]]:
		pointer.add_target(pair[0], parts.get(pair[1]))
	# Printed markings move with the latch and are part of its click surface.
	if parts.has("ElementReleaseTab"):
		for marking in parts.ElementReleaseTab.find_children("*", "MeshInstance3D", true, false):
			pointer.add_target("element_latch", marking)
	for pair in [["platen_left_latch", "PlatenLatchLeft"], ["platen_right_latch", "PlatenLatchRight"]]:
		var latch: Node3D = parts.get(pair[1])
		if latch:
			pointer.add_target(pair[0], latch.find_child("Rear latch paddle*", true, false))
	pointer.add_target("cover", parts.get("Cover"))
	for id in CabinetPose.HINGES:
		var part: String = "ChassisGrip" if id == "chassis_tilt" else CabinetPose.HINGES[id][0]
		pointer.add_target(id, parts.get(part))
	pointer.add_target("grille", parts.get("VentGrille"))
	pointer.add_target("clutch_grip", parts.get("HandCycleWheel"))
	pointer.add_target("clutch_trip", parts.get("ClutchLockoutGrip"))
	# Keep the edge guide selectable on its hinged table.
	pointer.add_target("paper_edge_guide", parts.get("PaperEdgeGuide"))
	for node in selector_case:
		pointer.add_blocker(node)
	for name in ["Dual pitch margin scale", "Front top cover", "SerenaPlaten"]:
		var node := model.find_child(name, true, false) as Node3D
		if node:
			pointer.add_blocker(node)

func build_service_handles(stage: Node3D) -> void:
	var marker := SphereMesh.new()
	marker.radius = 0.34
	marker.height = 0.68
	marker.radial_segments = 12
	marker.rings = 6
	for medium in consumable_materials:
		for suffix in ["guide_0", "guide_1", "guide_2", "guide_3", "leader", "wind"]:
			var id: String = medium + "_" + suffix
			var node := MeshInstance3D.new()
			node.mesh = marker
			node.material_override = consumable_materials[medium][1]
			stage.add_child(node)
			node.hide()
			service_handles[id] = node
			pointer.add_target(id, node)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, 0.20, 0.032)
	leader_span.mesh = mesh
	stage.add_child(leader_span)
	leader_span.hide()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.45
	ring.outer_radius = 0.69
	ring.rings = 16
	ring.ring_segments = 8
	seat_guide.mesh = ring
	seat_guide_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	seat_guide.material_override = seat_guide_material
	stage.add_child(seat_guide)
	seat_guide.hide()

func cabinet_grab_end(id: String, point: Vector3, away_at_start: bool) -> Vector3:
	return CabinetPose.grab_end(self, id, point, away_at_start)

func service_target_visible(id: String) -> bool:
	if id in ["rotate_spring", "tilt_tape", "rotate_tape"]:
		return service.away.has("cardholder") and service.cover_open
	if id in ["clutch_grip", "clutch_trip"]:
		return service.away.has("chassis_tilt") and not service.is_busy()
	if id in ["deflector", "front_roll", "rear_roll", "cardholder"] and not service.away.has("platen"):
		return false
	if id == "bottom":
		return true
	if not service.cover_open or service.cover_position < 0.8:
		return false
	if id.begins_with("ribbon_"):
		return id == "ribbon_lever" or service.load_mode == "ribbon"
	if id.begins_with("tape_"):
		return id == "tape_lever" or service.load_mode == "tape"
	return true

func place_service_handles() -> void:
	seat_guide.hide()
	if service_grab and Service.PARTS.has(service_grab.id) and service.away.has(service_grab.id):
		var id: String = service_grab.id
		var node: Node3D = parts[Service.PARTS[id].node]
		var offset: Vector3 = service_grab.preview.get("part_offset", service.offset(id))
		seat_guide.global_position = node.global_position - offset + Vector3.UP * 0.22
		var aligned: bool = id != "element" or absf(float(service_grab.preview.get("element_angle",
			service_grab.element_angle))) <= service_grab.SEAT_TOLERANCE
		seat_guide_material.albedo_color = Color("#93dec5") if aligned else Color("#fab17b")
		seat_guide.show()
	var medium := service.load_mode
	var step := int(service.threaded.get(medium, 5))
	var prefix := "Ribbon" if medium == "ribbon" else "Correction"
	var ready := not service.away.has("cassette" if medium == "ribbon" else "supply")
	leader_span.hide()
	for id: String in service_handles:
		var marker: MeshInstance3D = service_handles[id]
		var suffix := id.trim_prefix(medium + "_")
		marker.visible = ready and not service.is_busy() and service_target_visible(id) and (
			(step < 4 and suffix in ["guide_%d" % step, "leader"]) or
			(step == 4 and suffix == "wind" and (medium == "ribbon" or not service.away.has("takeup"))))
		if not marker.visible:
			continue
		var route := step if suffix == "leader" else step + 1
		var guide: Node3D = parts[prefix + "Route%d" % route]
		if suffix == "wind":
			guide = parts.get("RibbonWindHub" if medium == "ribbon" else "CorrectionTakeup", guide)
		marker.global_position = guide.global_position + Vector3.UP * (0.9 if suffix == "leader" else 0.6)
	if not service_grab or not service_grab.preview.has("leader_pixel") or not service_handles.has(medium + "_leader"):
		return
	var anchor: Vector3 = service_handles[medium + "_leader"].global_position
	var pixel := pointer.viewport_point(service_grab.preview.leader_pixel)
	var point = Plane(camera.global_basis.z, anchor).intersects_ray(camera.project_ray_origin(pixel), preload("res://machines/ReadingLens.gd").screen_ray(camera,pixel))
	if point == null or anchor.distance_squared_to(point) < 0.0001:
		return
	var delta: Vector3 = point - anchor
	var along := delta.normalized()
	var normal := camera.global_basis.z
	var width := normal.cross(along).normalized()
	leader_span.global_transform = Transform3D(Basis(delta, width, normal), (anchor + Vector3(point)) * 0.5)
	leader_span.material_override = consumable_materials[medium][1]
	leader_span.show()

func bind_selector(mesh: Node3D):
	for child in mesh.find_children("Serena*", "Node3D", true, false):
		var id := str(child.name).trim_prefix("Serena")
		if not parts.has(id):
			parts[id] = child
			rest[id] = child.transform
	var release := mesh.find_child("Element release tab", true, false) as Node3D
	if release:
		parts.ElementReleaseTab = release
		rest.ElementReleaseTab = release.transform
	for pattern in ["*side*cheek*", "Continuous enamel cabinet", "Key well",
			"Inset black bottom pan", "Painted lower pan return", "Rear mains cord", "SerenaCover"]:
		for child in mesh.find_children(pattern, "Node3D", true, false):
			selector_case.append(child)
	for pattern in ["Key *", "Legend *", "Rubber foot*", "Frame bed", "Dual pitch margin scale",
			"10-pitch graduations", "12-pitch graduations", "SerenaMarginRack", "SerenaTabRack"]:
		for child in mesh.find_children(pattern, "Node3D", true, false):
			if child.get_parent() != release: selector_occluders.append(child)
	for pattern in ["Ribbon cassette *", "Cassette spool window*", "Carrier casting"]:
		for child in mesh.find_children(pattern, "Node3D", true, false):
			tape_occluders.append(child)
	for tape in ["Tilt", "Rotate"]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("#79dfef") if tape == "Tilt" else Color("#ffc176")
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tape_materials[tape] = material

func move_selector_part(id: String, delta: Vector3):
	if parts.has(id):
		parts[id].position = rest[id].origin + delta

func set_selector_pose(pose: Dictionary):
	var motion: Dictionary = pose.get("selector", {})
	var key_depths: Dictionary = pose.get("print_keys", {})
	var lever_depth := float(motion.get("key_lever", 0.0))
	for depth: float in key_depths.values():
		lever_depth = maxf(lever_depth, depth)
	rotate_part("SelectorKeylever", Vector3.RIGHT, 3.5 * lever_depth)
	move_selector_part("SelectorInterposer", Vector3(
		0, -0.40 * float(motion.get("interposer_down", 0.0)),
		0.60 * float(motion.get("interposer_forward", 0.0))))
	var forward: Dictionary = motion.get("positive_latches_forward", {})
	var down: Dictionary = motion.get("positive_latches_down", {})
	var bails: Dictionary = motion.get("selector_bails", {})
	var lugs: Dictionary = motion.get("lugs", {})
	for channel in SELECTOR_LATCHES:
		var suffix: String = SELECTOR_LATCHES[channel]
		var lug: Node3D = parts.get("InterposerLug" + suffix)
		if lug:
			lug.visible = lugs.get(channel, channel != "t2")
		var release := float(motion.get("negative_five_release", 0.0) if channel == "neg5" else forward.get(channel, 0.0))
		move_selector_part("Latch" + suffix, Vector3(0, -0.52 * float(down.get(channel, 0.0)), 0.46 * release))
		rotate_part("SelectorBail" + suffix, Vector3.RIGHT, 11.0 * float(bails.get(channel, 0.0)))
	rotate_part("SelectorBailCommon", Vector3.RIGHT, 10.0 * float(motion.get("common_bail", 0.0)))
	move_selector_part("PositiveBail", Vector3.DOWN * 0.52 * float(motion.get("positive_bail", 0.0)))
	move_selector_part("NegativeBail", Vector3.UP * 0.52 * float(motion.get("negative_bail", 0.0)))
	var tilt := float(motion.get("tilt_output", 0.0))
	var rotate := float(motion.get("rotate_output", 0.0))
	var tilt_left := 0.52 * float(down.get("t1", 0.0))
	var tilt_right := 0.52 * float(down.get("t2", 0.0))
	rotate_part("TiltBalanceBeam", Vector3.BACK, rad_to_deg(atan2(tilt_left - tilt_right, 1.02)))
	move_selector_part("TiltBalanceBeam", Vector3.DOWN * (tilt_left + tilt_right) * 0.5)
	rotate_part("TiltDifferential", Vector3.RIGHT, 7.0 * tilt)
	rotate_part("RotateDifferential", Vector3.RIGHT, 4.2 * rotate)
	move_selector_part("TiltArm", Vector3(-0.16 * tilt, 0, 0))
	move_selector_part("RotateArm", Vector3(-ROTATE_PULLEY_STEP_CM * rotate, 0, 0))
	var case_steps := float(pose.get("rotate", 0.0)) - rotate
	move_selector_part("ShiftArm", Vector3(ROTATE_PULLEY_STEP_CM * case_steps, 0, 0))
	for tape in ["Tilt", "Rotate"]:
		update_tape(tape)

func update_tape(tape: String):
	for index in 3:
		var span: Node3D = parts.get(tape + "Span" + str(index))
		var start: Node3D = parts.get(tape + "Tape" + str(index * 2))
		var end: Node3D = parts.get(tape + "Tape" + str(index * 2 + 1))
		if not span or not start or not end:
			continue
		var delta := end.global_position - start.global_position
		if delta.length_squared() < 0.000001:
			continue
		var direction := Quaternion(Vector3.RIGHT, delta.normalized())
		var shape := Basis(direction) * Basis.from_scale(Vector3(delta.length(), 1, 1))
		span.global_transform = Transform3D(shape, (start.global_position + end.global_position) * 0.5)

func build_platen_sheet(stage: Node3D):
	var stock := StandardMaterial3D.new()
	stock.albedo_color = Color("#f0e7d2")
	stock.roughness = 0.95
	stock.cull_mode = BaseMaterial3D.CULL_DISABLED
	platen_paper.material_override = stock
	stage.add_child(platen_paper)
	update_paper_mesh()

func build_loose_stock(stage: Node3D) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(STOCK_WIDTH, STOCK_HEIGHT)
	loose_stock.mesh = plane
	loose_stock.material_override = loose_material
	loose_material.albedo_color = Color("#f3ead7")
	loose_material.roughness = 0.95
	loose_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	loose_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	stage.add_child(loose_stock)
	loose_stock.position = STAGED_PAPER
	loose_stock.rotation.y = 0.64
	loose_stock.hide()
	pointer.add_target("loose_sheet", loose_stock)

func set_loose_impressions(image: Image) -> void:
	loose_material.albedo_color = Color.WHITE
	loose_material.albedo_texture = ImageTexture.create_from_image(image)

func paper_direction() -> Vector3:
	return Vector3(0.0, cos(PAPER_RELEASE), -sin(PAPER_RELEASE))

func in_paper_throat(pixel: Vector2) -> bool:
	var throat := PLATEN_CENTER + Vector3(0.0, 2.6, -0.4)
	var left := pointer.screen_point(throat + Vector3.LEFT * 15.1)
	var right := pointer.screen_point(throat + Vector3.RIGHT * 15.1)
	var tolerance := maxf(18.0, left.distance_to(right) * 0.13)
	return Geometry2D.get_closest_point_to_segment(pixel, left, right).distance_to(pixel) <= tolerance

func paper_grip_at_contact(origin_units: int) -> Vector2:
	return paper_flex.registration_at(float(origin_units)*MM_PER_UNIT/10.)

func stock_width() -> float:
	return Ink.stock_bounds(postcard).size.x * CM_PER_PIXEL

func paper_top() -> float:
	var start := PRINT_ANGLE - Ink.POSTCARD_BOUNDS.position.y * CM_PER_PIXEL / SHEET_RADIUS if postcard else INITIAL_PAPER_TOP
	return start + active_line * Ink.LINE_PIXELS * CM_PER_PIXEL / SHEET_RADIUS

func paper_bottom() -> float:
	if postcard:
		return maxf(PAPER_BOTTOM, paper_top() - Ink.POSTCARD_BOUNDS.size.y * CM_PER_PIXEL / SHEET_RADIUS)
	return PAPER_BOTTOM

func update_paper_mesh():
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := paper_top()
	var bottom := paper_bottom()
	if top <= bottom:
		platen_paper.mesh = null
		return
	append_paper_surface(surface, -stock_width() / 2.0, stock_width() / 2.0,
		top, bottom, top, bottom, SHEET_RADIUS)
	platen_paper.mesh = surface.commit()

func set_impressions(marks: Array[Dictionary], glyphs: Dictionary, baseline: float,
		inferred_glyphs: Dictionary = {}):
	if not model_available:
		return
	var old_bounds := paper_ink.bounds
	if not paper_ink.update(marks, specimen, glyphs, baseline, inferred_glyphs, postcard):
		return
	# With the same footprint the existing mesh and UVs still apply.
	if old_bounds == paper_ink.bounds and source_baseline == baseline and ink_material.albedo_texture == paper_ink.texture:
		return
	source_baseline = baseline
	ink_material.albedo_texture = paper_ink.texture
	update_ink_mesh()

func update_ink_mesh():
	platen_ink.mesh = null
	if not paper_ink.texture:
		return

	var height := float(paper_ink.texture.get_height())
	var angle_per_pixel := CM_PER_PIXEL / SHEET_RADIUS
	var top := PRINT_ANGLE + (source_baseline +
		(active_line - paper_ink.first_line) * Ink.LINE_PIXELS) * angle_per_pixel
	var bottom := top - height * angle_per_pixel
	var visible_top := minf(top, paper_top())
	var visible_bottom := maxf(bottom, paper_bottom())
	if visible_top <= visible_bottom:
		return

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var left := paper_ink.left_pixel * CM_PER_PIXEL
	var right := left + paper_ink.texture.get_width() * CM_PER_PIXEL
	append_paper_surface(surface, left, right, visible_top, visible_bottom, top, bottom,
		SHEET_RADIUS + 0.012)
	platen_ink.mesh = surface.commit()

func append_paper_surface(surface: SurfaceTool, left: float, right: float, visible_top: float,
		visible_bottom: float, top: float, bottom: float, radius: float):
	if visible_top > PAPER_RELEASE:
		var flat_bottom := maxf(visible_bottom, PAPER_RELEASE)
		var strips := maxi(1,ceili((visible_top-flat_bottom)*SHEET_RADIUS/.65))
		for i in strips:
			var a := lerpf(visible_top,flat_bottom,float(i)/strips)
			var b := lerpf(visible_top,flat_bottom,float(i+1)/strips)
			var v := inverse_lerp(top,bottom,a)
			append_strip(surface,left,right,a,b,radius,Rect2(0.,v,1.,inverse_lerp(top,bottom,b)-v))
	var curved_top := minf(visible_top, PAPER_RELEASE)
	if curved_top <= visible_bottom:
		return
	var strips := ceili((curved_top - visible_bottom) / 0.052)
	for index in strips:
		var a := lerpf(curved_top, visible_bottom, float(index) / strips)
		var b := lerpf(curved_top, visible_bottom, float(index + 1) / strips)
		var v := inverse_lerp(top, bottom, a)
		var next_v := inverse_lerp(top, bottom, b)
		append_strip(surface, left, right, a, b, radius, Rect2(0.0, v, 1.0, next_v - v))

func append_strip(surface: SurfaceTool, left: float, right: float, top: float, bottom: float,
		radius: float, uv: Rect2):
	var slices := 1 if is_zero_approx(paper_skew) else maxi(1, ceili((right - left) / 1.5))
	if paper_flex.active(): slices = maxi(1,ceili((right-left)/.85))
	for index in slices:
		var a := float(index) / slices
		var b := float(index + 1) / slices
		append_paper_quad(surface, lerpf(left, right, a), lerpf(left, right, b), top, bottom, radius,
			Rect2(uv.position.x + a * uv.size.x, uv.position.y, (b - a) * uv.size.x, uv.size.y))

func append_paper_quad(surface: SurfaceTool, left: float, right: float, top: float, bottom: float,
		radius: float, uv: Rect2):
	var points := [
		registered_paper_point(left, top, radius), registered_paper_point(right, top, radius),
		registered_paper_point(right, bottom, radius), registered_paper_point(left, bottom, radius),
	]
	var uvs := [uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]
	# Adjacent strips share the tangent at their edge, including where the
	# page rolls over the rear casting. Ink uses the same surface normal.
	var normals := PackedVector3Array()
	for corner in [Vector2(left,top),Vector2(right,top),Vector2(right,bottom),Vector2(left,bottom)]:
		if corner.y<PAPER_RELEASE and not paper_flex.active() and is_zero_approx(paper_skew):
			normals.append(Vector3(0.,sin(corner.y),cos(corner.y)))
		else:
			var tangent := registered_paper_point(corner.x,corner.y+.025,radius)-registered_paper_point(corner.x,corner.y-.025,radius)
			var across := Vector3.RIGHT
			if paper_flex.active() or not is_zero_approx(paper_skew):
				across=registered_paper_point(corner.x+.05,corner.y,radius)-registered_paper_point(corner.x-.05,corner.y,radius)
			normals.append(across.cross(tangent).normalized())
	for index in [0, 1, 2, 0, 2, 3]:
		surface.set_normal(normals[index])
		surface.set_uv(uvs[index])
		surface.add_vertex(points[index])

func platen_point(x: float, angle: float, radius: float) -> Vector3:
	var arc := minf(angle, PAPER_RELEASE)
	var extension := maxf(0.0, angle - PAPER_RELEASE) * SHEET_RADIUS
	
	var exit := PLATEN_CENTER + Vector3(x,sin(arc)*radius,cos(arc)*radius)
	if extension <= 0.: return exit
	var length := maxf(extension,(paper_top()-PAPER_RELEASE)*SHEET_RADIUS)
	var bend := clampf(.0085*length,.008,.19)
	const Gravity = preload("res://machines/PaperGravity.gd")
	var launch := PI*.5-PAPER_RELEASE
	var curve := Gravity.arc(extension,launch,bend)
	var heading := maxf(-1.48,launch-bend*extension)
	var skin := radius-SHEET_RADIUS
	exit = PLATEN_CENTER+Vector3(x,sin(arc)*SHEET_RADIUS,cos(arc)*SHEET_RADIUS)
	var point := exit+Vector3(0.,curve.x,-curve.y)
	# Feed unused arc length across the deck and let the page hang past its
	# far edge. Clamping height alone would pile long sheets up on the deck.
	var deck := 16.17
	var cosine := cos(launch)+(deck-exit.y)*bend
	if cosine <= 1. and absf(x)<=19.44 and service.amount.get("case",0.)<.01:
		var touch_run := (launch+acos(cosine))/bend
		if extension>=touch_run:
			var touch_back := -exit.z+Gravity.arc(touch_run,launch,bend).y
			if touch_back>=11.88 and touch_back<=16.85:
				var slide := minf(extension-touch_run,16.85-touch_back)
				var beyond := extension-touch_run-slide
				var free := Gravity.arc(beyond,0.,bend)
				point=Vector3(x,deck+free.x,-touch_back-slide-free.y)
				heading=maxf(-1.48,-bend*beyond)
	point+=skin*Vector3(0.,cos(heading),sin(heading))
	return paper_case_contact(point,radius)

func paper_case_contact(point: Vector3, radius: float) -> Vector3:
	if absf(point.x)>19.44 or service.amount.get("case",0.)>.01: return point
	# Model-space rear table lip, enamel deck, crest and shoulder.
	var rear := -point.z
	var height := -INF
	if rear>=11.88 and rear<=12.10 and service.amount.get("paper_table",0.)<.01: height=16.10
	if rear>=12.10 and rear<=16.85: height=lerpf(16.,16.14,clampf((rear-12.7)/4.15,0.,1.))
	elif rear>16.85 and rear<=18.70: height=lerpf(16.14,12.20,(rear-16.85)/1.85)
	point.y=maxf(point.y,height+.025+radius-SHEET_RADIUS)
	return point

func registered_paper_point(x: float, angle: float, radius: float) -> Vector3:
	var baseline := PRINT_ANGLE + active_line * Ink.LINE_PIXELS * CM_PER_PIXEL / SHEET_RADIUS
	var unwrapped := Vector2(x, (baseline - angle) * SHEET_RADIUS).rotated(paper_skew)
	var physical_angle := baseline - unwrapped.y / SHEET_RADIUS
	var point := platen_point(unwrapped.x + paper_offset,physical_angle,radius)
	return paper_flex.deform(x,angle,point,physical_angle,radius)

func add_light(stage: Node3D, angles: Vector3, tint: Color, brightness: float):
	var light := DirectionalLight3D.new()
	light.set_layer_mask_value(2, true)
	light.set_layer_mask_value(3, true)
	light.set_layer_mask_value(4, true)
	light.set_layer_mask_value(5, true)
	light.set_layer_mask_value(Overview.LAYER, true)
	light.set_layer_mask_value(DETENT_LAYER, true)
	light.set_layer_mask_value(RIBBON_LAYER, true)
	light.set_layer_mask_value(BACKSPACE_LAYER, true)
	light.set_layer_mask_value(tape_service.LAYER, true)
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = brightness
	stage.add_child(light)

func set_return_pose(pose: Dictionary):
	var carrier_x := float(pose.position) * MM_PER_UNIT / 10.0
	var cord_turn := rad_to_deg(-carrier_x / 0.86)
	rotate_part("ReturnClutch", Vector3.RIGHT, float(pose.get("drive_angle", 0.0)))
	rotate_part("ReturnDrum", Vector3.FORWARD, cord_turn)
	rotate_part("ReturnPinion", Vector3.RIGHT, cord_turn * 1.17 / 0.83)
	for id in ["ReturnPulleyFront", "ReturnPulleyRear"]:
		rotate_part(id, Vector3.UP, rad_to_deg(carrier_x / 0.48))
	if parts.has("ReturnCordRun"):
		parts.ReturnCordRun.scale.x = (18.0 + carrier_x) / 18.0
	var spring := parts.get("EscapeSpring") as MeshInstance3D
	if spring and spring.get_blend_shape_count() == 1:
		spring.set_blend_shape_value(0, clampf(inverse_lerp(float(Cycle.MAX_POSITION),float(Cycle.MIN_POSITION),float(pose.position)), 0, 1))
	var winding := parts.get("ReturnWinding") as MeshInstance3D
	if winding and winding.get_blend_shape_count() == 1:
		winding.set_blend_shape_value(0, float(pose.get("return_drive", 0.0)))
	var cam := float(pose.get("return_cam", 0.0))
	rotate_part("ReturnCam", Vector3.RIGHT, 360.0 * cam)
	rotate_part("ReturnFollower", Vector3.RIGHT, 8.0 * (1.0 - cos(TAU * cam)))
	var latched := float(pose.get("return_latch", 0.0))
	rotate_part("ReturnShoe", Vector3.RIGHT, 12.0 * latched)
	rotate_part("ReturnLatch", Vector3.RIGHT, 15.0 * latched)
	var lift := float(pose.get("escape_pawl", 0.0))
	rotate_part("ReturnEscapementPawl", Vector3.RIGHT, -15.0 * latched)
	move_selector_part("ReturnEscapementPawl", Vector3(float(pose.get("escape_slide", 0.0)) * MM_PER_UNIT / 10.0, 0, -.23 * lift))
	rotate_part("EscapeRack", Vector3.RIGHT, 180.0 if int(pose.get("pitch", 12)) == 10 else 0.0)
	rotate_part("EscapeCam", Vector3.RIGHT, float(pose.get("shaft", 0.0)))
	rotate_part("EscapeFollower", Vector3.RIGHT, 18.0 * float(pose.get("escape_follower", 0.0)))
	move_selector_part("EscapeLink", Vector3.BACK * .16 * float(pose.get("escape_follower", 0.0)))
	rotate_part("EscapeTrigger", Vector3.RIGHT, 18.0 * float(pose.get("escape_trigger", 0.0)))
	move_selector_part("EscapeTrigger", Vector3.BACK * .20 * float(pose.get("correction_armed", 0.0)))
	rotate_part("EscapeTorque", Vector3.RIGHT, -30.0 * lift)
	for id in ["EscapePulley", "EscapeGuide"]:
		rotate_part(id, Vector3.UP, rad_to_deg(-carrier_x / .45))
	if parts.has("EscapeRun"):
		parts.EscapeRun.scale.x = (18.3 - carrier_x) / 18.3
	# Rack endplay loads the keeper as the line-lock finger banks on the stop.
	# Margin release permits travel through that stop.
	var contact := 1.0 - smoothstep(0.0, 0.15, absf(carrier_x - float(pose.get("left_margin", -600)) * MM_PER_UNIT / 10.0))
	if pose.get("margin_released", false):
		contact = 0.0
	if parts.has("MarginRack"):
		parts.MarginRack.position.x = rest.MarginRack.origin.x - 0.10 * contact
	rotate_part("ReturnOverbank", Vector3.UP, 11.0 * contact)
	move_selector_part("ReturnLink", Vector3.BACK * 0.10 * contact)
	rotate_part("ReturnKeeper", Vector3.RIGHT, 11.0 * contact)

func rotate_part(id: String, axis: Vector3, degrees: float):
	if parts.has(id):
		var node: Node3D = parts[id]
		node.transform = rest[id]
		node.rotate_object_local(axis, deg_to_rad(degrees))

func set_blades(stops: Array, degrees: float):
	for stop in stops:
		var index := clampi(roundi(float(stop) / 10.0) + 78, 0, 156)
		rotate_part("TabBlade%03d" % index, Vector3.RIGHT, degrees)

func set_paper_pose(pose: Dictionary):
	var hand: Dictionary = pose.get("paper_hand", {})
	var line := float(hand.get("line", pose.get("line", 0.0)))
	var next_offset := float(hand.get("paper_offset", pose.get("paper_offset", 0.0)))
	var next_skew := float(hand.get("paper_skew", pose.get("paper_skew", 0.0)))
	var loaded := bool(pose.get("paper_loaded", true))
	var next_postcard := bool(pose.get("postcard", false))
	var stock_changed := postcard != next_postcard
	postcard = next_postcard
	if stock_changed and loose_stock.mesh is PlaneMesh:
		loose_stock.mesh.size = Vector2(Ink.stock_bounds(postcard).size) * CM_PER_PIXEL
	var sheet_delta := line - active_line if loaded == paper_loaded else 0.0
	if loaded != paper_loaded:
		if skip_sheet_animation:
			skip_sheet_animation = false
		elif sheet_node.is_inside_tree():
			animate_sheet_change(loaded)
		paper_loaded = loaded
		platen_paper.visible = loaded
		platen_ink.visible = loaded
		loose_stock.visible = not loaded
	if not is_instance_valid(sheet_transition) or not sheet_transition.is_running():
		sheet_node.position = paper_direction() * float(hand.get("sheet_lift", 0.0))
	loose_stock.position = STAGED_PAPER + Vector3(hand.get("loose_offset", Vector3.ZERO))
	if hand.get("insert", false):
		loose_stock.position = PLATEN_CENTER + Vector3(float(hand.get("insert_offset", 0.0)), 7.3, -4.3)
	loose_stock.rotation.y = 0.0 if hand.get("insert", false) else 0.64
	loose_stock.rotation.x = -0.62 if hand.get("insert", false) else 0.0
	if stock_changed or not is_equal_approx(line, active_line) or not is_equal_approx(next_offset, paper_offset) or not is_equal_approx(next_skew, paper_skew):
		active_line = line
		paper_offset = next_offset
		paper_skew = next_skew
		if platen_paper.is_inside_tree():
			update_paper_mesh()
		update_ink_mesh()
	var bail := float(hand.get("bail", pose.get("paper_bail", 0.0)))
	paper_flex.contacts(bail,Vector2(hand.get("bail_left_x",pose.get("bail_left_x",-14.1)),hand.get("bail_right_x",pose.get("bail_right_x",11.6))))
	var release := float(hand.get("paper_release", pose.get("paper_release", 0.0)))
	var turn := float(hand.get("platen_turn", pose.get("platen_turn", line)))
	var turn_delta := turn - platen_turn
	if is_zero_approx(bail):
		var bail_delta := sheet_delta if loaded else turn_delta
		bail_roller_turn = fposmod(bail_roller_turn +
			bail_delta * PLATEN_DEGREES_PER_LINE * 1.87 / 0.43, 360.0)
	if is_zero_approx(release):
		feed_roller_turn = fposmod(feed_roller_turn +
			turn_delta * PLATEN_DEGREES_PER_LINE * 1.87 / 0.55, 360.0)
	platen_turn = turn
	rotate_part("PlatenFeed", Vector3.RIGHT, -platen_turn * PLATEN_DEGREES_PER_LINE)
	var ratchet := float(hand.get("ratchet_turn", pose.get("ratchet_turn", platen_turn)))
	rotate_part("IndexRatchet", Vector3.RIGHT, -ratchet * PLATEN_DEGREES_PER_LINE)
	if parts.has("VariableKnob"):
		parts.VariableKnob.position.x = rest.VariableKnob.origin.x + 0.35 * float(hand.get("platen_variable", pose.get("platen_variable", 0.0)))
	if parts.has("FeedRollRelease"):
		parts.FeedRollRelease.position.y = rest.FeedRollRelease.origin.y - 0.45 * release
	rotate_part("HalfBackspace", Vector3.RIGHT, 36.0 * float(hand.get("half_backspace", 0.0)))
	rotate_part("LineFinder", Vector3.RIGHT, 28.0 * float(hand.get("line_finder", pose.get("platen_detent_release", 0.0))))
	rotate_part("LineSpacingSelector", Vector3.RIGHT, -54.0 * float(hand.get("spacing", float(pose.get("line_spacing", 1.0)) - 1.0)))
	rotate_part("PaperBail", Vector3.RIGHT, 55.0 * bail)
	rotate_part("PaperRelease", Vector3.RIGHT, 28.0 * release)
	rotate_part("BailRollerLeft", Vector3.RIGHT, bail_roller_turn)
	rotate_part("BailRollerRight", Vector3.RIGHT, bail_roller_turn)
	for roller in [["BailRollerLeft", "bail_left_x", -14.1], ["BailRollerRight", "bail_right_x", 11.6]]:
		if parts.has(roller[0]):
			parts[roller[0]].position.x = float(hand.get(roller[1], pose.get(roller[1], roller[2])))
	rotate_part("FeedRollFront", Vector3.RIGHT, feed_roller_turn)
	rotate_part("FeedRollRear", Vector3.RIGHT, feed_roller_turn)

func animate_sheet_change(loaded: bool):
	if sheet_transition:
		sheet_transition.kill()
	if is_instance_valid(departing_sheet):
		departing_sheet.queue_free()
		departing_sheet = null
	var lifted := Vector3(0.0, cos(PAPER_RELEASE), -sin(PAPER_RELEASE)) * 46.0
	sheet_transition = create_tween().set_trans(Tween.TRANS_QUAD)
	if loaded:
		sheet_node.position = lifted
		sheet_transition.set_ease(Tween.EASE_OUT)
		sheet_transition.tween_property(sheet_node, "position", Vector3.ZERO, 0.24)
		return
	departing_sheet = Node3D.new()
	sheet_node.get_parent().add_child(departing_sheet)
	departing_sheet.transform = sheet_node.transform
	for layer in [platen_paper, platen_ink]:
		if layer.mesh:
			var copy := MeshInstance3D.new()
			copy.transform = layer.transform
			copy.mesh = layer.mesh
			copy.material_override = layer.material_override.duplicate()
			departing_sheet.add_child(copy)
	sheet_node.position = Vector3.ZERO
	sheet_transition.set_ease(Tween.EASE_IN)
	sheet_transition.tween_property(departing_sheet, "position", lifted, 0.24)
	sheet_transition.tween_callback(departing_sheet.queue_free)

func set_pose(pose: Dictionary):
	set_keyboard_pose(pose)
	var hand: Dictionary = pose.get("model_keys", {})
	var stops: Array = pose.get("tab_stops", [])
	if stops != set_stops:
		set_blades(set_stops, 0.0)
		set_blades(stops, 32.0)
		set_stops = stops.duplicate()
	for pair in [["ExpressKey", "exp_key", "exp"],
			["TabKey", "tab_key", "tab"], ["MarginReleaseKey", "margin_release_key", "margin_release"]]:
		if parts.has(pair[0]):
			var depth := maxf(float(pose.get(pair[1], 0.0)), float(hand.get(pair[2], 0.0)))
			parts[pair[0]].position.y = rest[pair[0]].origin.y - 0.45 * depth
	var rocker := maxf(float(pose.get("tab_set_key", 0.0)), float(hand.get("tab_set", 0.0))) \
		- maxf(float(pose.get("tab_clear_key", 0.0)), float(hand.get("tab_clear", 0.0)))
	rotate_part("TabRocker", Vector3.RIGHT, 9.0 * rocker)
	rotate_part("TabRack", Vector3.RIGHT, 12.0 * rocker)
	if parts.has("TabMountStud"):
		tab_hardware.apply(self, pose)
	var paper_hand: Dictionary = pose.get("paper_hand", {})
	rotate_part("PitchSelector", Vector3.RIGHT, -39.0 * float(paper_hand.get("pitch", int(pose.get("pitch", 12)) == 10)))
	rotate_part("MarginRack", Vector3.RIGHT, -16.0 * float(pose.get("margin_release_key", 0.0)))
	rotate_part("LineLock", Vector3.RIGHT, -11.0 * float(pose.get("keyboard_locked", false)))
	rotate_part("ExpressBellcrank", Vector3.RIGHT, 13.0 * float(pose.get("exp_key", 0.0)))
	rotate_part("BellHammer", Vector3.RIGHT, -18.0 * float(pose.get("bell_hammer", 0.0)))
	for stop in [["LeftMarginStop", "left", -600], ["RightMarginStop", "right", 600]]:
		var node: Node3D = parts.get(stop[0])
		if node:
			var grabbed: bool = stop[1] == pose.get("margin_preview_side", "")
			var position: float = pose.margin_preview if grabbed else pose.get(stop[1] + "_margin", stop[2])
			node.position.x = position * MM_PER_UNIT / 10.0
			node.position.y = rest[stop[0]].origin.y - (0.10 if grabbed else 0.0)
	set_paper_pose(pose)
	set_return_pose(pose)
	rotate_part("IndexPawl", Vector3.RIGHT, 12.0 * float(pose.get("feed_pawl", 0.0)))
	if parts.has("ReturnKey"):
		parts.ReturnKey.position.y = rest.ReturnKey.origin.y - 0.45 * maxf(float(pose.get("return_key", 0.0)), float(hand.get("return", 0.0)))
	if parts.has("IndexKey"):
		parts.IndexKey.position.y = rest.IndexKey.origin.y - 0.45 * maxf(float(pose.get("index_key", 0.0)), float(hand.get("index", 0.0)))
	var x := float(pose.position) * MM_PER_UNIT / 10.0
	if parts.has("Carrier"):
		parts.Carrier.position.x = x
	rotate_part("Rocker", Vector3.RIGHT, float(calibration.get("rocker_degrees", -9.0)) * pose.rocker)
	rotate_part("Tilt", Vector3.RIGHT, float(calibration.get("tilt_degrees", 12.0)) * pose.tilt)
	rotate_part("Rotate", Vector3.UP, float(calibration.get("rotate_degrees", 360.0 / 22.0)) * pose.rotate)
	if parts.has("Rotate"):
		detent_hardware.apply(self, pose)
	rotate_part("CycleShaft", Vector3.RIGHT, fposmod(float(pose.get("shaft", 0.0)), 360.0))
	var correct_key := float(pose.get("correction_key", 0.0))
	# Both keys trip backspace. Each physical cap moves only on its own stroke.
	var back_key := maxf(0.0, float(pose.get("backspace", 0.0)))
	if parts.has("CorrectionKey"):
		parts.CorrectionKey.position.y = rest.CorrectionKey.origin.y - 0.45 * maxf(correct_key, float(hand.get("correct", 0.0)))
	if parts.has("BackspaceKey"):
		parts.BackspaceKey.position.y = rest.BackspaceKey.origin.y - 0.45 * maxf(back_key, float(hand.get("backspace", 0.0)))
	rotate_part("CorrectionInterposer", Vector3.RIGHT, 2.48 * correct_key)
	rotate_part("CorrectionLatch", Vector3.RIGHT, 12.0 * float(pose.get("correction_armed", 0.0)))
	var winding := fposmod(15.0 * float(pose.get("correction_feed", 0.0)), 360.0)
	rotate_part("CorrectionTakeup", Vector3.UP, winding)
	rotate_part("CorrectionSupply", Vector3.UP, -winding)
	if parts.has("RibbonLift"):
		# The three-position lift cam uses successive bands of the same film.
		var film_throw := float(calibration.get("ribbon_lift", 0.8)) - 0.11 * int(pose.get("ribbon_track", 0))
		parts.RibbonLift.position.y = rest.RibbonLift.origin.y + film_throw * float(pose.get("ribbon_lift", pose.ribbon))
	if parts.has("CorrectionLift"):
		var lift := clampf(float(pose.get("correction_lift", 0.0)), 0.0, 1.0)
		parts.CorrectionLift.position.y = rest.CorrectionLift.origin.y + float(calibration.get("correction_lift", 1.28)) * lift
	set_selector_pose(pose)
	overview_keys.update(self, pose)
	media_grab.observe(pose)
	set_service_pose(pose.get("paper_hand", {}))
	if parts.has("RibbonLift"):
		ribbon_hardware.apply(self, pose)
		backspace_hardware.apply(self, pose)
		space_hardware.apply(self, pose)
	set_clutch_pose(pose)
	var guide: Node3D = parts.get("PaperEdgeGuide")
	if guide:
		guide.position.x = rest.PaperEdgeGuide.origin.x + float(paper_hand.get("paper_edge_guide", pose.get("paper_edge_guide", 0.0)))
	SerenaCopy.apply(self, float(paper_hand.get("copy_setting", pose.get("copy_setting", 0))))
	SerenaImpression.apply(self, float(paper_hand.get("impression_setting", pose.get("impression_setting", 3))), paper_hand.get("impression_released", false), pose.get("print_follower", 0.0), pose.get("shaft", 0.0))
	if camera_mode == Overview.MODE:
		clutch_labels.active_parts = {
			"DriveMotor": pose.get("motor_pawl", 0.0) > 0.05,
			"CycleClutchLatch": pose.get("clutch_release", 0.0) > 0.05,
			"OverviewKeyPath": pose.get("selector", {}).get("interposer_forward", 0.0) > 0.05,
			"TypeElement": pose.rocker > 0.05 or pose.detent > 0.05,
			"ReturnEscapementPawl": pose.get("escape_pawl", 0.0) > 0.05,
			"IndexPawl": pose.get("feed_pawl", 0.0) > 0.05,
			"BackspaceRatchet": pose.get("backspace_driver", 0.0) > 0.01,
			"BackspaceKey": pose.get("backspace", 0.0) > 0.05,
			"CorrectionKey": pose.get("correction_key", 0.0) > 0.05,
			"SpaceKey": pose.get("space_key", 0.0) > 0.05,
			"SpaceInterlockInterposer": pose.get("space_stored", false),
			"SpaceBackspaceFollower": pose.get("space_drive", 0.0) > 0.05,
			"EscapeTrigger": pose.get("escape_trigger", 0.0) > 0.05,
			"TapeLiftArm": pose.get("tape_lift", 0.0) > 0.05,
			"RibbonLiftArm": pose.get("ribbon_lift", 0.0) > 0.05,
			"DetentTiltTip": pose.get("tilt_detent", 0.0) >= 0.999,
		}
	elif camera_mode == DETENT_VIEW:
		clutch_labels.active_parts = {"DetentTiltTip": float(pose.get("tilt_detent", 0.0)) >= 0.999,
			"DetentRotateTip": float(pose.get("rotate_detent", 0.0)) >= 0.999}
	elif camera_mode == BACKSPACE_VIEW:
		clutch_labels.active_parts = {
			"BackspaceDriverTooth": float(pose.get("backspace_pawl", 0.0)) > 0.8,
			"BackspaceRatchet": float(pose.get("backspace_driver", 0.0)) > 0.01}
	elif camera_mode == RIBBON_VIEW:
		clutch_labels.active_parts = {
			"RibbonLiftArm": float(pose.get("ribbon_lift", 0.0)) > 0.05,
			"TapeLiftArm": float(pose.get("tape_lift", 0.0)) > 0.05,
			"RibbonFeedWheel": float(pose.get("ribbon_feed", 0.0)) > 0.0 and float(pose.get("ribbon_feed", 0.0)) < 1.0,
			"TapeFeedPawl": float(pose.get("tape_feed_pawl", 0.0)) > 0.05}
	elif not clutch_labels.active_parts.is_empty():
		clutch_labels.active_parts.clear()
	update_camera(x)

func update_camera(x: float):
	if camera_mode != framed_mode:
		if framed_mode >= 0:
			pointer.cancel()
		if framed_mode == 0:
			free_camera_frame = {"orbit": camera_orbit, "pan": camera_pan, "zoom": camera_zoom, "lens": reading_offset}
		if camera_mode == 0:
			camera_orbit = free_camera_frame.orbit
			camera_pan = free_camera_frame.pan
			camera_zoom = free_camera_frame.zoom
			reading_offset = free_camera_frame.lens
		else:
			reset_camera_motion()
		framed_mode = camera_mode
	var target := Vector3(0, 10, -1)
	var offset := Vector3(30, 42, 62)
	if camera_mode == 1:
		target = Vector3(x, 13.2, -5.7)
		offset = Vector3(8, 9, 13)
	elif camera_mode == 2:
		target = Vector3(x, 13.0, -5.5)
		offset = Vector3(17, 5, 3)
	elif camera_mode == 3:
		target = Vector3(-1.0, 5.2, 7.4)
		offset = Vector3(8, 13, 17)
	elif camera_mode == 4:
		target = Vector3(0, 10, -3.0)
		offset = Vector3(4, 32, 33)
	elif camera_mode == 5:
		var cabinet := float(service.amount.get("case", 0.0))
		target = Vector3(- cabinet * 16.0, lerpf(11.0, 12.0, cabinet), -1.0 - cabinet * 3.0)
		offset = Vector3(24, 31, lerpf(72.0, 93.0, cabinet))
	elif camera_mode == 6:
		target = Vector3(7, 7.5, -7)
		offset = Vector3(18, 12, 16)
	elif camera_mode == 7:
		target = Vector3(x, 13.0, -3)
		offset = Vector3(8, 19, 17)
		if not service.away.is_empty():
			offset *= 1.62
	elif camera_mode == 9:
		target = Vector3(-19.8, 13.1, -12.2)
		offset = Vector3(-8.5, 5.5, -8.2)
	elif camera_mode == 10:
		target = Vector3(x + 1.3, 12.2, -4.6)
		offset = Vector3(8.4, 4.3, 3.8)
	elif camera_mode == 11:
		var clutch: Node3D = parts.get("CycleClutchLatch")
		target = clutch.global_position if clutch else Vector3(8, 8, -3)
		var ids := ["HandCycleWheel", "ClutchLockoutGrip", "CycleClutchLatch", "PrintKey_%02d" % PRINT_KEY_ORDER.find("m")]
		if parts.has_all(ids):
			target = Vector3.ZERO
			for id in ids:
				target += parts[id].global_position / ids.size()
		offset = Vector3(35, 9, 15)
	elif camera_mode == 12:
		var hub: Node3D = parts.get("MotorClutchHub")
		target = hub.global_position if hub else Vector3(8.65, 6.8, -10.9)
		offset = Vector3(6.2, 0.65, 0.5)
	elif camera_mode == 15 and parts.has("ReturnEscapementPawl"):
		target = parts.ReturnEscapementPawl.global_position + Vector3(0, 0, .58)
		offset = Vector3(-1.2, 2.5, -2.1)
	elif camera_mode == 16:
		target = Vector3(0, 16, -2)
		offset = Vector3(4, 51, 28)
	elif camera_mode == Overview.MODE:
		target = parts.ChassisFrame.to_global(Vector3(0, 8, -2))
		offset = Vector3(18, 40, 48) * maxf(1.0, 1.45 / maxf(size.x / maxf(size.y, 1.0), 0.1))
	elif camera_mode == DETENT_VIEW and parts.has("Rotate"):
		target = detent_hardware.focus() + Vector3.DOWN * 0.18
		offset = Vector3(-3.85, 1.32, 8.25) * maxf(1.0, 1.35 / maxf(size.aspect(), 0.1))
	elif camera_mode == BACKSPACE_VIEW and parts.has("ReturnDrum"):
		target = backspace_hardware.focus()
		offset = Vector3(-2.4, 2.4, -6.0) * maxf(1.0, 1.35 / maxf(size.aspect(), 0.1))
	elif camera_mode == RIBBON_VIEW and parts.has("RibbonLift"):
		target = ribbon_hardware.focus()
		offset = Vector3(4.4, 10.0, 14.0) * maxf(1.0, 1.35 / maxf(size.aspect(), 0.1))
	elif camera_mode == 14 and parts.has("ReturnShoe"):
		target = parts.ReturnShoe.global_position
		offset = Vector3(-5.8, 6.8, 10)
	elif camera_mode == 13 and parts.has("ChassisFrame"):
		target = parts.ChassisFrame.to_global(Vector3(0, 8, -4))
		offset = Vector3(-12, 22, 41)
	var show_case := camera_mode < 3 or camera_mode in [5, 7, 8, 16]
	if show_case != selector_case_visible:
		selector_case_visible = show_case
		for part in selector_case:
			part.visible = show_case
	var show_selector_context := camera_mode < 3 or camera_mode in [5, 7, 8, 13, 14, 16, Overview.MODE]
	if show_selector_context != selector_occluders_visible:
		selector_occluders_visible = show_selector_context
		for part in selector_occluders:
			part.visible = show_selector_context
	var hide_consumables := camera_mode in [4, 10]
	if impression_cutaway != (camera_mode == 10):
		impression_cutaway = camera_mode == 10
		for id in ["RibbonCassette", "RibbonLift", "CorrectionLift", "CorrectionSupply", "CorrectionTakeup"]:
			if parts.has(id):
				parts[id].visible = not impression_cutaway
	if hide_consumables != consumables_hidden:
		consumables_hidden = hide_consumables
		for part in tape_occluders:
			part.visible = not hide_consumables
	if tapes_highlighted != (camera_mode in [4, Overview.MODE]):
		tapes_highlighted = camera_mode in [4, Overview.MODE]
		for tape in ["Tilt", "Rotate"]:
			for index in 3:
				var span := parts.get(tape + "Span" + str(index)) as MeshInstance3D
				if span:
					span.material_override = tape_materials[tape] if tapes_highlighted else null
	match camera_mode:
		4: camera.cull_mask = (1 << (tape_service.LAYER - 1)) if service.away.has("cardholder") else 1
		11: camera.cull_mask = 2
		12: camera.cull_mask = 4
		13, 14: camera.cull_mask = 8
		15: camera.cull_mask = 16
		DETENT_VIEW: camera.cull_mask = 1 << (DETENT_LAYER - 1)
		BACKSPACE_VIEW: camera.cull_mask = 1 << (BACKSPACE_LAYER - 1)
		RIBBON_VIEW: camera.cull_mask = 1 << (RIBBON_LAYER - 1)
		Overview.MODE: camera.cull_mask = Overview.MASK | (1 << (tape_service.LAYER - 1))
		_: camera.cull_mask = 1
	# For the writing desk, narrow the viewing cone instead of moving
	# through the platen. Preserve the service cameras' dolly travel.
	var lens := minf(1.,camera_zoom) if camera_mode == 0 else 1.
	var distance := offset.length() * camera_zoom/lens
	if lens < 1.:
		var half_height := camera.near*tan(deg_to_rad(20.))
		camera.set_frustum(2.*half_height*lens,reading_offset*half_height,camera.near,camera.far)
	else:
		camera.set_perspective(40.,camera.near,camera.far)
	if platen_paper.material_override:
		var stock := platen_paper.material_override as StandardMaterial3D
		stock.albedo_color = Color("#f0e7d2").darkened(.20*(1.-smoothstep(.12,.42,lens)))
	camera_distance = distance
	var azimuth := atan2(offset.x, offset.z) + camera_orbit.x
	camera_base_elevation = asin(offset.y / offset.length())
	var elevation := clampf(camera_base_elevation + camera_orbit.y, -1.48, 1.48)
	var eye := Vector3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation))
	target += camera_pan
	camera.position = target + eye * distance
	camera.look_at(target)
	clutch_labels.inspection = camera_mode
	clutch_labels.visible = camera_mode in [11, 13, 14, 15, 16] or (camera_mode in [Overview.MODE, DETENT_VIEW, RIBBON_VIEW, BACKSPACE_VIEW] and overview_labels_enabled) or (camera_mode == 4 and service.away.has("cardholder"))
	if camera_mode == 16:
		clutch_labels.show_paper_feed(service.away)
	if clutch_labels.visible:
		clutch_labels.queue_redraw()

func reset_camera_motion():
	camera_orbit = Vector2.ZERO
	camera_pan = Vector3.ZERO
	camera_zoom = 1.0
	reading_offset = Vector2.ZERO

func _gui_input(event: InputEvent):
	if pointer.handle(event):
		accept_event()
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var old := camera_zoom
			camera_zoom = clampf(old * Lens.step(event.button_index == MOUSE_BUTTON_WHEEL_UP), .11/Lens.EXTRA if camera_mode==0 else .11, 3.)
			if camera_mode == 0:
				reading_offset = Lens.shift(reading_offset,event.position,size,minf(1.,old),camera_zoom)
				if camera_zoom >= .999999:
					reading_offset = Vector2.ZERO
					camera_zoom = maxf(1.,camera_zoom)
			accept_event()
		elif event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if event.pressed and event.double_click and event.button_index == MOUSE_BUTTON_RIGHT:
				reset_camera_motion()
			accept_event()
	elif event is InputEventMouseMotion:
		var right := bool(event.button_mask & MOUSE_BUTTON_MASK_RIGHT)
		var pan: bool = bool(event.button_mask & MOUSE_BUTTON_MASK_MIDDLE) or (right and event.ctrl_pressed)
		if pan:
			var scale := 2.0 * camera_distance * tan(deg_to_rad(20.)) * (minf(1.,camera_zoom) if camera_mode==0 else 1.) / maxf(size.y, 1.0)
			camera_pan += scale * (-camera.global_basis.x * event.relative.x + camera.global_basis.y * event.relative.y)
			accept_event()
		elif right:
			camera_orbit.x = wrapf(camera_orbit.x - 0.009 * event.relative.x, -PI, PI)
			camera_orbit.y = clampf(camera_orbit.y + 0.008 * event.relative.y,
				-1.48 - camera_base_elevation, 1.48 - camera_base_elevation)
			accept_event()

func _get_tooltip(at_position: Vector2) -> String:
	var hint := pointer.tooltip(at_position)
	return tooltip_text if hint.is_empty() else hint

func service_displacement(id: String, offset: Vector3):
	var node: Node3D = parts.get(id)
	if node:
		var parent := node.get_parent_node_3d()
		node.position = rest[id].origin + parent.global_basis.inverse() * offset

func media_contact_coverage(medium: String, contact_pose: Dictionary = {}) -> Vector2:
	if not contact_pose.is_empty(): media_grab.observe(contact_pose)
	return media_grab.contact_coverage(medium)

func build_consumable_routes(stage: Node3D):
	var ribbon_mesh := BoxMesh.new()
	ribbon_mesh.size = Vector3(1, 0.52, 0.025)
	var tape_mesh := BoxMesh.new()
	tape_mesh.size = Vector3(1, 0.37, 0.025)
	for medium in ["ribbon", "tape"]:
		var prefix := "Ribbon" if medium == "ribbon" else "Correction"
		if not parts.has(prefix + "Route5"):
			continue
		var standard := StandardMaterial3D.new()
		standard.albedo_color = Color("#242120") if medium == "ribbon" else Color("#eee4cb")
		standard.roughness = 0.75
		var highlight := StandardMaterial3D.new()
		highlight.albedo_color = Color("#ffbe75") if medium == "ribbon" else Color("#85dce9")
		highlight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		consumable_materials[medium] = [standard, highlight]
		var spans: Array[MeshInstance3D] = []
		for index in 5:
			var span := MeshInstance3D.new()
			span.name = prefix + "Path%d" % index
			span.mesh = ribbon_mesh if medium == "ribbon" else tape_mesh
			span.material_override = standard
			span.set_layer_mask_value(RIBBON_LAYER, true)
			span.set_layer_mask_value(Overview.LAYER, true)
			stage.add_child(span)
			spans.append(span)
			media_grab.add(medium,index,span)
		consumable_spans[medium] = spans
		var old_span: Node3D = parts.get("RibbonSpan" if medium == "ribbon" else "TapeSpan")
		if old_span:
			old_span.hide()

func set_consumable_routes():
	for medium in consumable_spans:
		var prefix := "Ribbon" if medium == "ribbon" else "Correction"
		var spans: Array = consumable_spans[medium]
		var loose := service.away.has("cassette") if medium == "ribbon" else service.away.has("supply")
		for index in spans.size():
			var span: MeshInstance3D = spans[index]
			var end_parked: bool = medium == "tape" and index == 4 and service.away.has("takeup")
			span.visible = camera_mode != 10 and not loose and not end_parked and index < int(service.threaded[medium])
			if not span.visible:
				continue
			var start: Node3D = parts[prefix + "Route%d" % index]
			var end: Node3D = parts[prefix + "Route%d" % (index + 1)]
			var delta := end.global_position - start.global_position
			if delta.length_squared() < 0.000001:
				span.hide()
				continue
			var along := delta.normalized()
			var width_axis := Vector3.FORWARD if absf(along.y) > 0.995 else Vector3.UP
			var width := (width_axis - along * along.dot(width_axis)).normalized()
			var facing := along.cross(width)
			span.global_transform = Transform3D(Basis(delta, width, facing),
				(start.global_position + end.global_position) * 0.5)
			span.material_override = consumable_materials[medium][int(service.load_mode == medium)]
			media_grab.update_shape(media_grab.spans[media_grab.id_for(medium,index)])

func set_service_pose(hand: Dictionary):
	var grab: Dictionary = service_grab.preview if service_grab else {}
	var cover := float(hand.get("cover", service.cover_position))
	rotate_part("Cover", Vector3.RIGHT, -69.0 * smoothstep(0.0, 1.0, cover))
	var angle := float(grab.get("element_angle", service_grab.element_angle if service_grab else 0.0))
	rotate_part("TypeElement", Vector3.UP, angle)
	for id in Service.PARTS:
		var offset: Vector3 = grab.part_offset if grab.get("part_id") == id else service.offset(id)
		service_displacement(Service.PARTS[id].node, offset)
	tape_service.pose(self, grab)
	service_displacement("IndexRatchet", service.offset("platen"))
	if grab.get("part_id") == "platen":
		service_displacement("IndexRatchet", grab.part_offset)
	for pair in [["PlatenLatchLeft", "platen_left_latch"], ["PlatenLatchRight", "platen_right_latch"]]:
		rotate_part(pair[0], Vector3.RIGHT, -24.0 * float(grab.get(pair[1], service.platen_latches[pair[1]])))
	var element_latch := smoothstep(0.0, 0.1, float(service.amount.get("element", 0.0)))
	element_latch = float(grab.get("element_latch", maxf(element_latch, float(service_grab != null and service_grab.latch_open))))
	rotate_part("ElementReleaseTab", Vector3.RIGHT, -55.0 * element_latch)
	var ribbon_load := float(grab.get("ribbon_lever", service.lever_progress.ribbon))
	var tape_load := float(grab.get("tape_lever", service.lever_progress.tape))
	rotate_part("RibbonLoadLever", Vector3.UP, rad_to_deg(-0.95 * ribbon_load))
	if parts.has("RibbonLift") and ribbon_load > 0.0:
		parts.RibbonLift.position.y += 1.0 * ribbon_load
	rotate_part("TapeLoadLever", Vector3.UP, rad_to_deg(0.65 * tape_load))
	rotate_part("TapeGuideRelease", Vector3.UP, rad_to_deg(0.65 * tape_load))
	rotate_part("TapeSeparator", Vector3.RIGHT, rad_to_deg(0.55 * tape_load))
	rotate_part("TapeFeedSwing", Vector3.UP, rad_to_deg(-0.55 * tape_load))
	rotate_part("RibbonWindHub", Vector3.UP, float(grab.wind_angle) if grab.get("wind_medium") == "ribbon" else 0.0)
	if parts.has("CorrectionTakeup") and grab.get("wind_medium") == "tape":
		parts.CorrectionTakeup.rotate_object_local(Vector3.UP, deg_to_rad(float(grab.wind_angle)))
	CabinetPose.apply(self, grab)
	set_consumable_routes()
	place_service_handles()

func advance_service(delta: float, rotor_speed: float):
	service.advance(delta)
	media_grab.tick(delta)
	motor_rate = rotor_speed

func set_clutch_pose(pose: Dictionary):
	drive_belt.set_travel(float(pose.get("belt_travel", 0.0)))
	motor_angle = float(pose.get("motor_angle", 0.0))
	var pawl := float(pose.get("motor_pawl", 0.0))
	rotate_part("MotorClutchHub", Vector3.RIGHT, motor_angle)
	for side in ["A", "B"]:
		rotate_part("MotorClutchPawl" + side, Vector3.RIGHT, -12.0 * pawl)
		var spring := parts.get("MotorClutchSpring" + side) as MeshInstance3D
		if spring and spring.get_blend_shape_count() == 1:
			spring.set_blend_shape_value(0, pawl)
	var drive := float(pose.get("drive_angle", 0.0))
	var shaft := float(pose.get("shaft", 0.0))
	var released := float(pose.get("clutch_release", 0.0))
	var lockout := float(pose.get("lockout_clear", false))
	for id in ["MotorPulley", "ClutchPulley", "HandCycleWheel"]:
		rotate_part(id, Vector3.RIGHT, drive)
	rotate_part("CycleClutchSleeve", Vector3.RIGHT, shaft + float(pose.get("sleeve_lead", 0.0)))
	var winding := parts.get("ClutchWinding") as MeshInstance3D
	if winding and winding.get_blend_shape_count() == 1:
		winding.set_blend_shape_value(0, clampf(float(pose.get("sleeve_lead", 0.0)) / 2.0, 0.0, 1.0))
	rotate_part("CycleClutchLatch", Vector3.RIGHT, -12.0 * released)
	move_selector_part("CycleClutchLink", Vector3.BACK * 0.35 * released)
	var spring: Node3D = parts.get("CycleReleaseSpring")
	if spring:
		spring.scale.z = rest.CycleReleaseSpring.basis.get_scale().z * (1.0 - 0.35 / 1.50 * released)
	rotate_part("CycleLatchPawl", Vector3.RIGHT, 18.0 * float(pose.get("latch_pawl", 0.0)))
	rotate_part("CycleCheckPawl", Vector3.RIGHT, -10.0 * float(pose.get("check_pawl", 0.0)))
	rotate_part("ClutchLockout", Vector3.RIGHT, -30.0 * lockout)
	rotate_part("LockoutInterposer", Vector3.RIGHT, 12.0 * lockout)
	if parts.has("HandCycleWheel"):
		parts.HandCycleWheel.visible = service.away.has("chassis_tilt")

func set_keyboard_pose(pose: Dictionary):
	var depths: Dictionary = pose.get("print_keys", {})
	for key in posed_print_keys:
		if not depths.has(key):
			move_selector_part("PrintKey_%02d" % PRINT_KEY_ORDER.find(key), Vector3.ZERO)
	for key in depths:
		var index := PRINT_KEY_ORDER.find(key)
		if index >= 0:
			move_selector_part("PrintKey_%02d" % index, Vector3.DOWN * float(depths[key]) * 0.45)
	posed_print_keys = depths.keys()
	var hand: Dictionary = pose.get("model_keys", {})
	var rocker := -5.0 if pose.get("motor_on", false) else 5.0
	if hand.has("power_on"):
		rocker = lerpf(rocker, -8.0, float(hand.power_on))
	if hand.has("power_off"):
		rocker = lerpf(rocker, 8.0, float(hand.power_off))
	rotate_part("PowerSwitch", Vector3.RIGHT, rocker)
	var shift_down := maxf(float(pose.get("shift_key", 0.0)), float(pose.get("shift_lock", false)))
	move_selector_part("LeftShiftKey", Vector3.DOWN * maxf(shift_down, float(hand.get("left_shift", 0.0))) * 0.45)
	move_selector_part("RightShiftKey", Vector3.DOWN * maxf(shift_down, float(hand.get("right_shift", 0.0))) * 0.45)
	move_selector_part("LockKey", Vector3.DOWN * maxf(float(pose.get("shift_lock", false)), float(hand.get("shift_lock", 0.0))) * 0.45)
