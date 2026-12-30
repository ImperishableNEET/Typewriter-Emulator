extends SubViewportContainer
const Lens = preload("res://machines/ReadingLens.gd")
## Operator viewport for Hilda's articulated GLB. Writer owns the strike and
## sheet state. The escapement steps after the slug touches the ribbon.
signal key_pressed(shifted: bool)
signal printing_key_pressed(key: String, shifted: bool, strength: float)
signal cover_changed(open: bool)
signal carriage_control_requested(control: String, value: float)
signal escapement_phase_changed(phase: String)
signal carriage_controls_changed
signal return_grabbed
signal return_travel_stopped
signal return_pulled
signal return_travel_started(columns: float)

const PLATEN_CENTER := Vector3(0, 1.12, -1.03)
const PAPER_RADIUS := 0.122
const COLUMN_PITCH := 0.0254
const Transfer = preload("res://machines/hilda/HildaTransfer.gd")
const CONTACT_PHASE := Transfer.TRIP
const CAMERA_TARGET := Vector3(0.32, 0.99, -0.12)
const PAPER_BAIL := "Paper bail"
const BAIL_ROLLERS := {"Left bail roller": "bail_left", "Right bail roller": "bail_right"}
const BAIL_PIVOT := &"HildaPaperBail"
const BAIL_SWING := -50.0 * PI / 180.0
const BAIL_RAIL := Vector2(-1.29, 1.29)
const BAIL_ROLLER_WIDTH := 0.18
const MOUNTED_POSTCARD := "Mounted postcard"
const INSTALLED_RIBBON := "Installed ribbon"
const PAPER_SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float close_exposure = 1.0;
uniform sampler2D page : source_color, filter_linear;
void fragment() {
	// The page is a two-sided sheet. Use its actual face orientation
	// for lighting without rebuilding the normals on every feed step.
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	vec3 inked = texture(page, UV).rgb;
	vec3 stock = texture(page, vec2(0.0)).rgb;
	ALBEDO = FRONT_FACING ? inked : mix(stock, inked, 0.06);
	ALBEDO *= close_exposure;
	ROUGHNESS = 1.0;
}
"""
const PIVOTS := [&"HildaCarriage", &"HildaRibbonCover", &"HildaShiftBasket",
	&"HildaLeftShift", &"HildaRightShift", &"HildaPlatenRoll", &"HildaReturnLever",
	&"HildaLineSpacingSelector", &"HildaPaperSupport", &"HildaPaperSupportSlide",
	&"HildaCarriageRelease", &"HildaMarginRelease", &"HildaShiftLock", &"HildaTabClearAll",
	BAIL_PIVOT, &"HildaBailRollerLeft", &"HildaBailRollerRight",
	&"HildaMarginStopLeft", &"HildaMarginStopRight", &"HildaMarginClaspLeft", &"HildaMarginClaspRight"]
const SERVICE_HANDLES := {
	"Left knob":"HildaPlatenKnobLeft", "Right knob":"HildaPlatenKnobRight",
	"Return":"HildaReturnGrip", "Spacing":"HildaLineSpacingHandle",
	"Carriage release":"Formed right carriage release thumbpiece", "Margin release":"Key 2-01",
	"Margin left":"HildaMarginStopLeft", "Margin right":"HildaMarginStopRight",
	"Shift left":"Key 4-01", "Shift right":"Key 4-12", "Shift Lock":"Key 3-01",
	"Clear all tabs":"Right-end tabulator clearance paddle",
	PAPER_BAIL:"HildaBailRod", "Left bail roller":"HildaBailRollerLeft", "Right bail roller":"HildaBailRollerRight"}
const TAB_PARTS := {
	"tab": ["Key 1-13", "Key 1-13 stem", "Key 1-13 lever"],
	"tab_clear": ["Tab clear"],
	"tab_set": ["Tab set"]}
const BACKSPACE_PARTS := ["Key 2-13", "Key 2-13 stem", "Key 2-13 lever"]
const BACKSPACE_TRAIN := [&"HildaBackspaceCrank", &"HildaBackspaceWire", &"HildaBackspaceTransfer", &"HildaBackspacePull", &"HildaBackspaceDog"]
var backspace_view := false
var overview_labels := preload("res://machines/MechanismLabels.gd").new()
var backspace_detail := SubViewport.new()
var backspace_inset := TextureRect.new()
var backspace_origin := 0.0
var backspace_target := 0.0
const RETURN_SWING := 0.43
const SELECTOR_STEP := 0.16
const PointerStroke := preload("res://machines/PointerStroke.gd")
const COVER_HANDLE := "Ribbon cover"

var writer
var view := SubViewport.new()
var world := Node3D.new()
var camera := Camera3D.new()
var model: Node3D
var pivots: Dictionary = {}
var rest: Dictionary = {}
var key_meshes: Array[MeshInstance3D] = []
var caps: Dictionary = {}
var actions: Dictionary = {}
var linkage = preload("res://machines/hilda/HildaLinkage.gd").new()
var posed_key := ""
const ESCAPE_PARTS := [&"HildaUniversalBar", &"HildaHoldingDog", &"HildaReceivingDog",
	&"HildaEscapeWheel", &"HildaCarriageRack", &"HildaDrawDrum", &"HildaDrawband"]
var correcting_space := 0.0
var escape_phase := "Holding dog"
var spacebar: MeshInstance3D
var spacebar_rest := Transform3D.IDENTITY
const RIBBON_PARTS := {"Left spool":"HildaSpoolLeft", "Right spool":"HildaSpoolRight",
	"Left reverse":"HildaRibbonReverseLeft", "Right reverse":"HildaRibbonReverseRight", "Ribbon selector":"HildaColorLever"}
const RIBBON_MODES := ["Black", "Stencil", "Red"]
var ribbon_parts := {}
var spool_grab_path := PackedVector2Array()
var spool_grab_fraction := 0.0
var ribbon_route = preload("res://machines/hilda/HildaRibbonRoute.gd").new()
var ribbon_runs: Array[Dictionary] = []
var ribbon_forks: Array[Dictionary] = []
var sheet := MeshInstance3D.new()
var sheet_material := ShaderMaterial.new()
var last_texture: Texture2D
var paper_shape := Vector3(-1, -1, -1)
var queue: Array[Dictionary] = []
var elapsed := 0.0
var cover_open := false
var cover_depth := 0.0
var hand_paper = preload("res://machines/hilda/HildaPaperHandling.gd").new()
var postcard_flex = preload("res://machines/hilda/HildaPostcardFlex.gd").new()
var postcard_pointer = preload("res://machines/hilda/HildaPostcardPointer.gd").new()
var postcard_raster: Image
var suppress_grab_orbit := false
var ribbon_pull = preload("res://machines/hilda/HildaRibbonPull.gd").new()
var return_pull = preload("res://machines/hilda/HildaReturnPull.gd").new()
var support_setting := 2
var support_travel := 2.0
var cover_hinge := Vector3.ZERO
var shift_held := false
var shift_depth := 0.0
var shift_drag := -1.0
var shift_started_locked := false
var replay_stroke := {}
var replay_sheet: Image
var yaw := 0.22
var elevation := 0.48
var distance := 7.45
var lens_zoom := 1.0
var lens_offset := Vector2.ZERO
var rear_view := false
var carriage_view := false
var linkage_view := false
var escapement_view := false
var escape_labels := preload("res://machines/MechanismLabels.gd").new()
var rear_fill:DirectionalLight3D
var orbiting := false
var panning := false
var camera_pan := Vector3.ZERO
var handle_grab := ""
var registration_pulled := false
var pull_axis := Vector2.ZERO
var left_knob:Node3D
var knob_home:Vector3
var ratchet:Node3D
var ratchet_home:Transform3D
var grab_start := Vector2.ZERO
var grab_axis := Vector2.UP
var grab_start_feed := 0.0
var grab_start_detent := 0
var grab_moved := false
var grab_travel_px := 12.0
var selected_detent := -1
var return_preload := 0.0
var return_arm: MeshInstance3D
var control_meshes: Dictionary = {}
var handle_faces: Dictionary = {}
var tab_pivots: Dictionary = {}
var tab_held := ""
var tab_playing := ""
var tab_depth := 0.0
var carriage_release_key := false
var margin_release_key := false
var carriage_grab_column := 0.0
var margin_grab_column := 0.0
var carriage_grab_bypass := false
var margin_preview := 0.0
var bail_grab_value := 0.0
var bail_grab_raster: Image
var bail_grab_path := PackedVector2Array()
var print_grab := PointerStroke.new()
var grabbed_key := ""
var lodged_depths := {}
var caught_origin := 0.0
var grabbed_shift := false
var action_meshes: Dictionary = {}
var action_path := PackedVector2Array()
var pick_barriers: Array[MeshInstance3D] = []
var cover_grab_depth := 0.0
var suppress_orbit := false

func setup(w) -> void:
	writer = w
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_2X
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(view)
	view.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#e8f0f0")
	env.ambient_light_energy = 0.31
	env.ambient_light_sky_contribution = 0.0
	# Polished metal needs a room to mirror. A plain shell hides it from view.
	env.sky = preload("res://machines/hilda/HildaRoom.gd").sky()
	env.sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var surroundings := WorldEnvironment.new()
	surroundings.environment = env
	world.add_child(surroundings)
	var shell := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 60.0
	ball.height = 120.0
	shell.mesh = ball
	var plain := StandardMaterial3D.new()
	plain.albedo_color = Color("#29362f")
	plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plain.cull_mode = BaseMaterial3D.CULL_FRONT
	shell.material_override = plain
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.layers = 0xFFFFF
	world.add_child(shell)
	_light(Vector3(-3, 5, 4), 0.19, Color("#fff4e5"), true)
	rear_fill = _light(Vector3(2, 2, -4), 0.075, Color("#f2eee6"), false)
	var bench_light := _light(Vector3(1.5, 2.2, 3.5), 0.90, Color("#fff6e5"), false)
	bench_light.layers = 6
	var overview_light := _light(Vector3(2.5, 2.1, 3), 0.33, Color("#fff4e5"), false)
	overview_light.layers = 8
	world.add_child(camera)
	camera.current = true
	camera.fov = 35
	camera.near = 0.035
	_frame()
	var scene := load(str(writer.machine_profile.geometry_path)) as PackedScene
	if scene == null:
		push_error("Hilda operator geometry failed to load: " + str(writer.machine_profile.geometry_path))
		return
	model = scene.instantiate() as Node3D
	world.add_child(model)
	escape_labels.camera = camera
	escape_labels.captions = [
		["HildaEscapeWheel", "Escapement wheel", Vector2(30, -70)],
		["HildaHoldingDog", "26   Loose dog", Vector2(-145, -26)],
		["HildaRocker", "28   Rocker", Vector2(65, 20)],
	]
	for id in ["HildaEscapeWheel", "HildaHoldingDog", "HildaReceivingDog", "HildaUniversalBar",
			"HildaDogBracket", "HildaRocker", "HildaDogSpring", "HildaRockerSpring", "HildaSpaceTrip", "HildaCarriageRack", "HildaDrawband", "HildaDrawDrum"]:
		var part := model.find_child(id, true, false)
		if part:
			escape_labels.parts[id] = part
			for mesh in part.find_children("*", "MeshInstance3D", true, false):
				mesh.set_layer_mask_value(2, true)
	view.add_child(escape_labels)
	escape_labels.hide()
	for label in PIVOTS + BACKSPACE_TRAIN + ESCAPE_PARTS + [&"HildaDogBracket", &"HildaSpaceTrip", &"HildaRocker", &"HildaDogSpring", &"HildaRockerSpring"]:
		var node := model.find_child(label, true, false) as Node3D
		if node:
			pivots[label] = node
			rest[label] = node.transform
	# Fit the two modeled seats to the .32-pitch leading flank of the
	# imported 20-tooth wheel. Scene corrections, not Olympia tolerances.
	pivots.HildaReceivingDog.position.x -= .000744
	rest.HildaReceivingDog = pivots.HildaReceivingDog.transform
	star = model.find_child("Escapement star wheel",true,false)
	star_rest = star.mesh
	for label in ["26 Loose dog","28 Fixed pallet"]:
		var pallet := model.find_child(label,true,false) as MeshInstance3D
		pallets.append(pallet)
		pallet_rest.append(pallet.mesh)
	_fit_starwheel_screw()
	_register_printing_keys()
	_register_tab_controls()
	for id in BACKSPACE_TRAIN + [&"HildaEscapeWheel", &"HildaCarriageRack", &"HildaRocker", &"HildaRockerSpring", &"HildaDogBracket", &"HildaHoldingDog", &"HildaReceivingDog"]:
		for mesh in pivots[id].find_children("*", "MeshInstance3D", true, false):
			mesh.set_layer_mask_value(3, true)
	for mesh in tab_pivots["backspace"].find_children("*", "MeshInstance3D", true, false):
		mesh.set_layer_mask_value(3, true)
	_setup_backspace_detail()
	for label in SERVICE_HANDLES:
		var handle := model.find_child(SERVICE_HANDLES[label], true, false) as Node3D
		if handle and (not _is_bail_handle(label) or pivots.has(BAIL_PIVOT)):
			var meshes := handle.find_children("*", "MeshInstance3D", true, false)
			if handle is MeshInstance3D: meshes.push_front(handle)
			control_meshes[label] = meshes
			for mesh:MeshInstance3D in meshes:
				handle_faces[mesh] = mesh.mesh.get_faces()
	left_knob = model.find_child("HildaPlatenKnobLeft",true,false) as Node3D
	if left_knob: knob_home = left_knob.position
	ratchet = model.find_child("HildaPlatenRatchet",true,false) as Node3D
	if ratchet: ratchet_home = ratchet.transform
	linkage.setup(model, actions)
	spacebar = model.find_child("Spacebar", true, false) as MeshInstance3D
	if spacebar:
		spacebar_rest = spacebar.transform
		caps["Space"] = spacebar
	var cover: Node3D = pivots.get(&"HildaRibbonCover")
	if cover:
		cover_hinge = _rear_cover_hinge(cover)
		var cover_surfaces := cover.find_children("*", "MeshInstance3D", true, false)
		if cover is MeshInstance3D:
			cover_surfaces.push_front(cover)
		control_meshes[COVER_HANDLE] = cover_surfaces
		for surface: MeshInstance3D in cover_surfaces:
			handle_faces[surface] = surface.mesh.get_faces()
	for label in RIBBON_PARTS:
		var part := model.find_child(RIBBON_PARTS[label], true, false) as Node3D
		ribbon_parts[label] = {"part":part, "home":part.position}
		var surfaces := part.find_children("*", "MeshInstance3D", true, false)
		control_meshes[label] = surfaces
		for surface: MeshInstance3D in surfaces:
			handle_faces[surface] = surface.mesh.get_faces()
			control_meshes[COVER_HANDLE].erase(surface)
	for web: MeshInstance3D in model.find_children("Ribbon web*", "MeshInstance3D", true, false):
		var source := web.get_active_material(0) as StandardMaterial3D
		var fabric := StandardMaterial3D.new()
		fabric.albedo_color = source.albedo_color
		fabric.roughness = .83
		fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
		web.material_override = fabric
		ribbon_runs.append({"web":web})
	control_meshes["Ribbon vibrator"] = []
	for fork in model.find_children("Ribbon fork*", "MeshInstance3D", true, false):
		control_meshes["Ribbon vibrator"].append(fork)
		handle_faces[fork] = fork.mesh.get_faces()
		ribbon_forks.append({"fork":fork, "home":fork.position})
	ribbon_route.setup(self)
	ribbon_pull.setup(self)
	return_pull.setup(self)
	return_arm = model.find_child("Return formed chrome arm", true, false) as MeshInstance3D
	var carriage: Node3D = pivots.get(&"HildaCarriage", model)
	carriage.add_child(sheet)
	# The sheet's mounting points use model coordinates even if the imported
	# carriage pivot lives at its shaft, away from the model origin.
	sheet.global_transform = model.global_transform
	var shader := Shader.new()
	shader.code = PAPER_SHADER
	sheet_material.shader = shader
	sheet.material_override = sheet_material
	hand_paper.setup(self)
	postcard_flex.setup(self)
	for pattern in ["*lower casting", "Lower keyboard well", "Removable central rear casting",
			"Rear casting side seam*", "Notched ivory carriage rear"]:
		for surface: MeshInstance3D in model.find_children(pattern, "MeshInstance3D", true, false):
			pick_barriers.append(surface)
			handle_faces[surface] = surface.mesh.get_faces()
	var cover_shells: Array = pivots[&"HildaRibbonCover"].find_children("*", "MeshInstance3D", true, false)
	for surface in model.find_children("*", "MeshInstance3D", true, false):
		if surface != sheet and surface not in cover_shells and surface not in pick_barriers:
			surface.set_layer_mask_value(4, true)
	overview_labels.camera = camera
	overview_labels.parts = pivots
	overview_labels.captions = [
		["HildaUniversalBar", "Universal bar", Vector2(-110, 40)],
		["HildaDrawDrum", "Spring drum", Vector2(-70, 35)],
		["HildaEscapeWheel", "Escapement", Vector2(45, -44)],
		["HildaPlatenRoll", "Platen", Vector2(-64, -50)],
	]
	view.add_child(overview_labels)
	overview_labels.hide()
	_pose_support()
	_backspace_pose(0, 0, false)
	sync()

func _spool_point(label: String, fraction: float) -> Vector3:
	var home: Vector3 = ribbon_parts[label].home
	var bench := Vector3(signf(home.x) * 2.04, 0.055, 0.05)
	return home.lerp(bench,fraction) + Vector3.UP * sin(PI*fraction)*0.55

func _sync_ribbon() -> void:
	if ribbon_parts.is_empty(): return
	ribbon_pull.sync_route()
	var fraction := clampf(float(writer.data.ribbon_pos) / 6000.0, 0.0, 1.0)
	for hand in ["Left", "Right"]:
		var side := -1.0 if hand == "Left" else 1.0
		var spool: Dictionary = ribbon_parts[hand + " spool"]
		var seated: bool = writer.data.get("spool_" + hand, true)
		if handle_grab != hand + " spool" or not grab_moved:
			spool.part.position = _spool_point(hand + " spool", 0.0 if seated else 1.0)
		var fullness := fraction if side > 0 else 1.0 - fraction
		var radius := sqrt(lerpf(0.08 * 0.08, 0.24 * 0.24, fullness))
		spool.part.rotation.y = side * (radius - 0.18) * 14500.0
		for band: MeshInstance3D in spool.part.get_children():
			if not str(band.name).begins_with("Ribbon reel"): continue
			if band.get_aabb().size.y > 0.05:
				band.scale = Vector3(radius / 0.19, 1, radius / 0.19)
		if side < 0.: ribbon_pull.windings.x = radius - .19
		else: ribbon_pull.windings.y = radius - .19
		var lever: Dictionary = ribbon_parts[hand + " reverse"]
		lever.part.rotation.z = side * (0.11 if writer.data.direction == side else -0.11)
	ribbon_route.draw()
	ribbon_pull.draw()
	var selector: Dictionary = ribbon_parts["Ribbon selector"]
	selector.part.position = selector.home + Vector3(0,-0.028,0.075) * RIBBON_MODES.find(writer.data.ribbon)

func _operate_ribbon(label: String, reverse: bool) -> void:
	if label == "Ribbon selector":
		var detent := RIBBON_MODES.find(writer.data.ribbon)
		writer.data.ribbon = RIBBON_MODES[posmod(detent + (-1 if reverse else 1), 3)]
	elif label.ends_with("spool"):
		var key := "spool_" + label.get_slice(" ", 0)
		ribbon_route.seat(label,not writer.data.get(key, true))
	else:
		writer.data.direction = -1 if label == "Left reverse" else 1
	_sync_ribbon()
	carriage_controls_changed.emit()

func set_paper_support(setting: int) -> void:
	support_setting = clampi(setting, 0, 2)

func _pose_support() -> void:
	# Local X is across the carriage and local Y is up in the imported GLB.
	# Retract the inner ruler before laying the folded channel into its recess.
	var hinge: Node3D = pivots[&"HildaPaperSupport"]
	var inner: Node3D = pivots[&"HildaPaperSupportSlide"]
	var folded := 1.0 - smoothstep(0.0, 1.0, support_travel)
	var home: Transform3D = rest[&"HildaPaperSupport"]
	var flat := Basis(Vector3.RIGHT, -PI / 2.0) * Basis(Vector3.BACK, -PI / 2.0)
	hinge.transform = home * Transform3D(Basis.IDENTITY.slerp(flat, folded), Vector3.ZERO)
	inner.position = rest[&"HildaPaperSupportSlide"].origin - Vector3.UP * (1.17 * (1.0 - smoothstep(1.0, 2.0, support_travel)))

func _register_printing_keys() -> void:
	var nodes := {}
	var part_names: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://machines/hilda/part_names.json"))
	for node in model.find_children("*", "Node3D", true, false):
		nodes[node.name] = node
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("#494640")
	metal.metallic = .65
	metal.roughness = .45
	for label in writer.meta.bars:
		var prefix := "Hilda" + str(part_names.get(label, label))
		var key := StringName(prefix + "Key")
		var link := StringName(prefix + "Link")
		var bar := StringName(prefix + "Bar")
		var cap := nodes.get(StringName(prefix + "Keycap")) as MeshInstance3D
		if not cap or not nodes.has(key) or not nodes.has(link) or not nodes.has(bar):
			push_error("Hilda GLB has an incomplete printing action for " + str(label))
			continue
		preload("res://machines/hilda/HildaSorts.gd").fit(nodes[bar],writer.machine_profile.keyboard.faces_for(label),writer,metal)
		actions[label] = [key, link, bar]
		caps[label] = cap
		for pivot in actions[label]:
			pivots[pivot] = nodes[pivot]
			rest[pivot] = nodes[pivot].transform
		var exposed: Array[MeshInstance3D] = []
		for surface in (nodes[bar] as Node3D).find_children("*", "MeshInstance3D", true, false):
			if not str(surface.name).contains("typeface"):
				exposed.append(surface)
		for surface in (nodes[link] as Node3D).find_children("*", "MeshInstance3D", true, false):
			exposed.append(surface)
		for suffix in ["KeyWire", "BarWire"]:
			var wire = nodes.get(StringName(prefix + suffix)) as MeshInstance3D
			if wire:
				exposed.append(wire)
		action_meshes["Action " + str(label)] = exposed
		for surface: MeshInstance3D in exposed:
			handle_faces[surface] = surface.mesh.get_faces()
		# Keep the first-action fixture's H cap at index zero.
		if label == "H": key_meshes.push_front(cap)
		else: key_meshes.append(cap)

func cap_for_key(label: String) -> MeshInstance3D:
	return caps.get(label)

var trace_enabled := true
var traced_key := ""
var trace_surfaces: Array = []
var trace_material := StandardMaterial3D.new()

func show_action_trace(key: String) -> void:
	if not linkage_view or escapement_view or not trace_enabled:
		key = ""
	if key == traced_key:
		return
	for mesh: MeshInstance3D in trace_surfaces:
		mesh.material_overlay = null
	trace_surfaces.clear()
	traced_key = key
	if key != "Space" and not actions.has(key):
		return
	trace_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trace_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trace_material.no_depth_test = true
	trace_material.render_priority = 2
	trace_material.albedo_color = Color(0.98, 0.66, 0.18, 0.50)
	for id in ESCAPE_PARTS:
		trace_surfaces.append_array(pivots[id].find_children("*", "MeshInstance3D", true, false))
	if key == "Space":
		trace_surfaces.append(spacebar)
		trace_surfaces.append_array(pivots[&"HildaSpaceTrip"].find_children("*", "MeshInstance3D", true, false))
	else:
		trace_surfaces.append_array(action_meshes["Action " + key])
		trace_surfaces.append_array(pivots[actions[key][0]].find_children("*", "MeshInstance3D", true, false))
	for mesh: MeshInstance3D in trace_surfaces:
		mesh.material_overlay = trace_material

func _register_tab_controls() -> void:
	# Photo 09 identifies all three caps. The GLB stores them as individual
	# frame children. Group each cap with its exposed lever.
	var parts_by_label := TAB_PARTS.duplicate()
	parts_by_label["backspace"] = BACKSPACE_PARTS
	for label: String in parts_by_label:
		var parts: Array = parts_by_label[label]
		var cap := model.find_child(parts[0], true, false) as MeshInstance3D
		if not cap:
			push_error("Missing Hilda tab control: " + label)
			continue
		var pivot := Node3D.new()
		cap.get_parent().add_child(pivot)
		# The upper key uses the printing-key fulcrum. Its position and the
		# travel of the front paddles are estimates from the resting geometry.
		pivot.position = rest[&"HildaBackspaceCrank"].origin if label == "backspace" else Vector3(cap.position.x, 0.36, -0.10)
		for part_name: String in parts:
			var part := model.find_child(part_name, true, false) as Node3D
			if part: part.reparent(pivot, true)
		tab_pivots[label] = pivot
		control_meshes[label] = [cap]
		handle_faces[cap] = cap.mesh.get_faces()

func _tab_pose(playing: String, depth: float) -> void:
	tab_playing = playing
	tab_depth = depth
	for label: String in tab_pivots:
		var amount := 1.0 if label == tab_held else (depth if label == playing else 0.0)
		var pivot: Node3D = tab_pivots[label]
		pivot.rotation.x = amount * (0.09 if label in ["tab", "backspace"] else 0.037)

func _light(at: Vector3, energy: float, color: Color, shadows: bool) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.set_layer_mask_value(2, true)
	light.set_layer_mask_value(3, true)
	light.set_layer_mask_value(4, true)
	world.add_child(light)
	light.position = at
	light.look_at(Vector3.ZERO)
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = shadows
	return light

func _frame() -> void:
	var target := Vector3(0.2, 0.79, -0.72) if rear_view else CAMERA_TARGET
	if linkage_view:
		target = Vector3(0.0, 0.44, 0.02)
	if escapement_view and escape_labels.parts.has("HildaEscapeWheel"):
		target = escape_labels.parts.HildaEscapeWheel.global_position + Vector3(0, -0.035, 0)
	if backspace_view:
		target = Vector3(0.84, 0.48, -0.15)
	if carriage_view and pivots.has(&"HildaCarriage"):
		var translation: Vector3 = pivots[&"HildaCarriage"].position - rest[&"HildaCarriage"].origin
		target = Vector3(-1.52, 1.18, -0.48) + translation
	target += camera_pan
	var aspect := maxf(size.x / maxf(size.y, 1.0), 0.5)
	var fit := maxf(1.0, 1.28 / aspect)
	camera.position = target + distance * fit * Vector3(sin(yaw) * cos(elevation), sin(elevation), cos(yaw) * cos(elevation))
	camera.look_at(target)
	if sheet_material.shader:
		sheet_material.set_shader_parameter("close_exposure",lerpf(1.,.52,smoothstep(3.4,10.,lens_zoom)))
	if lens_zoom == 1.:
		camera.set_perspective(35.,.035,camera.far)
	else:
		var half_height := .035*tan(deg_to_rad(17.5))
		camera.set_frustum(2.*half_height/lens_zoom,lens_offset*half_height,.035,camera.far)
	if escapement_view:
		escape_labels.queue_redraw()
	if overview_labels.visible:
		overview_labels.queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_instance_valid(camera) and camera.is_inside_tree():
		_frame()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not tab_held.is_empty():
		tab_held = ""
		_tab_pose(tab_playing, tab_depth)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if not handle_grab.is_empty():
			_end_handle(true)
		if not grabbed_key.is_empty():
			_finish_key_grab(true)
		orbiting = false
		panning = false
		suppress_orbit = false

func set_carriage_release(held: bool) -> void:
	if held and not writer.carriage_held():
		flush()
	carriage_release_key = held
	_update_carriage_release()

func _update_carriage_release() -> void:
	var previous: bool = writer.carriage_held()
	writer.set_carriage_release("right", carriage_release_key or handle_grab == "Carriage release")
	_rotate_pivot(&"HildaCarriageRelease", 0.22 if writer.carriage_held() else 0.0)
	sync()
	if previous != writer.carriage_held():
		carriage_controls_changed.emit()

func set_margin_release(held: bool) -> void:
	margin_release_key = held
	_update_margin_release()

func _update_margin_release() -> void:
	writer.set_margin_held(margin_release_key or handle_grab == "Margin release")
	_rotate_pivot(&"HildaMarginRelease", 0.065 if writer.margin_held else 0.0)
	carriage_controls_changed.emit()

func set_margin_stop(side: String, column: float) -> bool:
	if side not in ["left", "right"] or not is_finite(column) or writer.data.center_locked:
		return false
	var destination := roundi(column)
	if destination < writer.rail_left() or destination > writer.rail_right():
		return false
	if side == "left":
		if destination >= writer.data.right: return false
		writer.data.left = destination
	else:
		if destination <= writer.data.left: return false
		writer.data.right = destination
		writer.data.margin_released = false
	_pose_margin_stops()
	carriage_controls_changed.emit()
	return true

func _pose_margin_stops() -> void:
	var centre: float = float(writer.dimensions().x) * 0.5 / float(writer.PITCH) - float(writer.MARGIN) / float(writer.PITCH) - 0.5
	for side: String in ["left", "right"]:
		var squeezing := handle_grab == "Margin " + side
		var column: float = margin_preview if squeezing else float(writer.data[side])
		var suffix: String = side.capitalize()
		var id := StringName("HildaMarginStop" + suffix)
		if not pivots.has(id): continue
		var rider: Node3D = pivots[id]
		rider.position.x = (column - centre) * COLUMN_PITCH
		_rotate_pivot(StringName("HildaMarginClasp" + suffix), -0.25 if squeezing else 0.0)

func release_carriage_controls() -> void:
	carriage_release_key = false
	margin_release_key = false
	suppress_grab_orbit = false
	if _is_bail_handle(handle_grab) or handle_grab in ["Carriage release", "Margin release", "Margin left", "Margin right", "Shift left", "Shift right", MOUNTED_POSTCARD, INSTALLED_RIBBON, "Ribbon leader", "Left spool", "Right spool"]:
		_end_handle(true)
	_update_carriage_release()
	_update_margin_release()

func set_rear_view(enabled: bool) -> void:
	overview_labels.hide()
	backspace_view = false
	backspace_inset.hide()
	backspace_detail.render_target_update_mode = SubViewport.UPDATE_DISABLED
	escapement_view = false
	escape_labels.hide()
	camera.cull_mask = 1
	if linkage_view:
		linkage_view = false
		show_action_trace("")
		for surface in pick_barriers:
			surface.show()
	carriage_view = false
	rear_view = enabled
	yaw = PI if enabled else 0.22
	elevation = 0.14 if enabled else 0.48
	distance = 6.5 if enabled else 7.45
	camera_pan = Vector3.ZERO
	lens_zoom = 1.
	lens_offset = Vector2.ZERO
	rear_fill.light_energy = 0.42 if enabled else 0.075
	_frame()

func set_carriage_view(enabled: bool) -> void:
	set_rear_view(false)
	carriage_view = enabled
	if enabled:
		yaw = -1.05
		elevation = 0.76
		distance = 3.05
	_frame()

func set_linkage_view() -> void:
	set_rear_view(false)
	linkage_view = true
	for surface in pick_barriers:
		surface.hide()
	yaw = 0.42
	elevation = -0.69
	distance = 4.1
	_frame()

func set_internal_overview() -> void:
	set_linkage_view()
	camera.cull_mask = 8
	overview_labels.show()
	camera_pan = Vector3(0.35, 0.15, 0)
	yaw = 0.92
	elevation = 0.13
	distance = 7.0
	_frame()

func set_escapement_view() -> void:
	set_linkage_view()
	escapement_view = true
	show_action_trace("")
	escape_labels.show()
	camera.cull_mask = 2
	yaw = 0.46
	elevation = 0.12
	distance = 0.85
	_frame()

func _setup_backspace_detail() -> void:
	backspace_detail.size = Vector2i(600, 360)
	backspace_detail.world_3d = view.world_3d
	backspace_detail.render_target_update_mode = SubViewport.UPDATE_DISABLED
	world.add_child(backspace_detail)
	var detail_camera := Camera3D.new()
	backspace_detail.add_child(detail_camera)
	detail_camera.cull_mask = 4
	detail_camera.near = 0.01
	detail_camera.fov = 28
	var focus: Vector3 = pivots[&"HildaEscapeWheel"].global_position + Vector3(0.095, -0.035, 0)
	detail_camera.position = focus + Vector3(0.04, 0.12, 0.72)
	detail_camera.look_at(focus)
	detail_camera.current = true
	backspace_inset.texture = backspace_detail.get_texture()
	backspace_inset.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backspace_inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backspace_inset)
	backspace_inset.anchor_left = 0.65
	backspace_inset.anchor_right = 0.99
	backspace_inset.anchor_top = 0.015
	backspace_inset.anchor_bottom = 0.33
	backspace_inset.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	backspace_inset.hide()

func set_backspace_view() -> void:
	set_linkage_view()
	backspace_view = true
	backspace_detail.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	backspace_inset.show()
	camera.cull_mask = 4
	yaw = 0.98
	elevation = 0.46
	distance = 2.75
	_frame()

func _backspace_pose(depth: float, travel: float, caught: bool) -> void:
	_tab_pose("backspace", depth)
	_rotate_pivot(&"HildaBackspaceCrank", depth * 0.09)
	var wire: Node3D = pivots[&"HildaBackspaceWire"]
	var wire_home: Transform3D = rest[&"HildaBackspaceWire"]
	var crank: Node3D = pivots[&"HildaBackspaceCrank"]
	var crank_home: Transform3D = rest[&"HildaBackspaceCrank"]
	var start: Vector3 = crank.transform * (crank_home.affine_inverse() * wire_home.origin)
	# Close the longitudinal wire by rotating the rear bell crank on its
	# mounting pin. Its perpendicular output arm drives the transverse pull.
	var rear: Node3D = pivots[&"HildaBackspaceTransfer"]
	var rear_home: Transform3D = rest[&"HildaBackspaceTransfer"]
	var input := Vector3.RIGHT * 0.11
	var output := Vector3.FORWARD * 0.26
	var low := -0.16
	var high := 0.0
	for iteration in 16:
		var angle := (low + high) * 0.5
		var end := rear_home * input.rotated(Vector3.UP, angle)
		if end.distance_to(start) < 0.69: low = angle
		else: high = angle
	rear.transform = rear_home.rotated_local(Vector3.UP, (low + high) * 0.5)
	var span: Vector3 = rear.transform * input - start
	wire.transform = Transform3D(Basis.looking_at(span.normalized()), start)
	_offset_pivot(&"HildaBackspacePull", rear.transform * output - rear_home * output)
	var dog: Node3D = pivots[&"HildaBackspaceDog"]
	var clearance := 1.0 - smoothstep(0, 0.23, depth)
	if caught: clearance = 1.0 - smoothstep(0.85, 0.98, depth)
	dog.transform = rest[&"HildaBackspaceDog"].rotated_local(Vector3.FORWARD, 0.42 * clearance)
	var lift := 0.0 if caught else smoothstep(0.0, 0.30, travel) * (1.0 - smoothstep(0.72, 1.0, travel))
	_pose_dogs(lift, 0)
	if backspace_view:
		var description := "Holding dog caught previous tooth" if caught else ("Rack moving back" if travel > 0 else "Holding dog")
		escape_phase = description
		escapement_phase_changed.emit(description)

func _begin_backspace(pointer: Vector2, point: Vector3) -> void:
	flush()
	grabbed_key = "backspace"
	backspace_origin = writer.data.col
	var stop: int = writer.rail_left() if writer.margin_held or writer.data.col < writer.data.left else writer.data.left
	backspace_target = maxf(stop, backspace_origin - 1.0)
	if writer.data.center_locked or writer.carriage_held() or not writer.data.sheet_loaded or registration_pulled:
		backspace_target = backspace_origin
	print_grab.begin(pointer, _screen_direction(point, Vector3.DOWN * 0.08))

func _drag_backspace(pointer: Vector2) -> void:
	var depth := print_grab.drag(pointer)
	if not print_grab.tripped and depth >= 0.94:
		print_grab.tripped = true
		carriage_control_requested.emit("backspace", 1.0)
		backspace_target = writer.data.col
	var travel := smoothstep(0.23, 0.94, depth)
	var column := backspace_target if print_grab.tripped else lerpf(backspace_origin, backspace_target, travel)
	_place_column(column)
	_backspace_pose(depth, travel, print_grab.tripped and backspace_target != backspace_origin)

func _rotate_pivot(id: StringName, radians: float) -> void:
	if pivots.has(id):
		var home: Transform3D = rest[id]
		pivots[id].transform = home.rotated_local(Vector3.RIGHT, radians)

func _offset_pivot(id: StringName, offset: Vector3) -> void:
	if pivots.has(id):
		var node: Node3D = pivots[id]
		var home: Transform3D = rest[id]
		node.position = home.origin + offset

func _is_bail_handle(label: String) -> bool:
	return label == PAPER_BAIL or BAIL_ROLLERS.has(label)

const BAIL_SECONDS := .23
var bail_start := 0.
var bail_target := 0.
var bail_time := BAIL_SECONDS
var bail_sheet: Image

func bail_position() -> float:
	if bail_sheet != writer.raster or bail_time >= BAIL_SECONDS or bail_target != float(writer.data.bail_lift):
		return float(writer.data.bail_lift)
	return lerpf(bail_start,bail_target,smoothstep(0.,BAIL_SECONDS,bail_time))

func _swing_bail() -> void:
	bail_start = bail_position()
	bail_target = 1. if float(writer.data.bail_lift) < .5 else 0.
	bail_time = 0.
	bail_sheet = writer.raster
	writer.data.bail_lift = bail_target
	writer.data.bail_up = bail_target > .5
	carriage_controls_changed.emit()

func _pose_bail() -> void:
	_rotate_pivot(BAIL_PIVOT, BAIL_SWING * bail_position())
	for label: String in BAIL_ROLLERS:
		var id := StringName(SERVICE_HANDLES[label])
		if pivots.has(id):
			var roller: Node3D = pivots[id]
			roller.position.x = lerpf(BAIL_RAIL.x, BAIL_RAIL.y, float(writer.data[BAIL_ROLLERS[label]]))

func _set_bail_value(label: String, value: float) -> void:
	var gap := BAIL_ROLLER_WIDTH / (BAIL_RAIL.y - BAIL_RAIL.x)
	var key := "bail_lift" if label == PAPER_BAIL else str(BAIL_ROLLERS[label])
	match label:
		PAPER_BAIL:
			value = clampf(value, 0.0, 1.0)
			bail_sheet = null
			bail_time = BAIL_SECONDS
			writer.data.bail_up = value >= 0.5
		"Left bail roller":
			value = clampf(value, 0.0, maxf(0.0, float(writer.data.bail_right) - gap))
		"Right bail roller":
			value = clampf(value, minf(1.0, float(writer.data.bail_left) + gap), 1.0)
	if label != PAPER_BAIL and is_equal_approx(float(writer.data[key]), value): return
	writer.data[key] = value
	_pose_bail()
	if sheet.visible:
		postcard_flex.refresh()
		_shape_sheet(writer.dimensions(),float(writer.data.half))
	carriage_controls_changed.emit()

func set_shift(held: bool) -> void:
	shift_held = held

func set_cover_open(open: bool) -> void:
	if cover_open == open:
		return
	cover_open = open
	cover_changed.emit(open)

func _pose_cover(depth: float) -> void:
	cover_depth = clampf(depth, 0.0, 1.0)
	var hinge_rotation := Basis(Vector3.RIGHT, -0.92 * smoothstep(0.0, 1.0, cover_depth))
	pivots[&"HildaRibbonCover"].transform = rest[&"HildaRibbonCover"] * Transform3D(
		hinge_rotation, cover_hinge - hinge_rotation * cover_hinge)

func _rear_cover_hinge(cover: Node3D) -> Vector3:
	# Photograph 06 shows the front edge standing above the keys while the
	# rear edge stays beside the carriage. Estimate the hinge from that edge.
	var meshes := cover.find_children("*", "MeshInstance3D", true, false)
	if cover is MeshInstance3D:
		meshes.append(cover)
	var bounds := AABB()
	var first := true
	for child in meshes:
		var box: AABB = (cover.global_transform.affine_inverse() * child.global_transform) * child.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	return Vector3(bounds.get_center().x, bounds.position.y, bounds.position.z)

func _surface_point(x: float, depth: float) -> Vector3:
	# Follow the platen down the front, under its belly, then up the rear
	# paper table. The leading edge rises above the ribbon as lines feed.
	var rear := depth > PI*PAPER_RADIUS
	if depth >= 0. and not rear:
		var arc := depth/PAPER_RADIUS
		return PLATEN_CENTER+Vector3(x,-PAPER_RADIUS*sin(arc),PAPER_RADIUS*cos(arc))
	var run := depth-PI*PAPER_RADIUS if rear else -depth
	var curvature := 1.05 if writer.data.paper=="Postcard" else 2.05
	var exit := PLATEN_CENTER+Vector3(x,0.,-PAPER_RADIUS if rear else PAPER_RADIUS)
	var launch := 1.28 if rear else 1.55
	if rear:
		# The paper table guides the incoming run upright above the
		# margin rail before the unsupported length can sag backwards.
		var guided := minf(run,.135)
		exit.y += guided
		run -= guided
	else:
		# Follow the front quadrant to the roller nip. Hold its tangent
		# beyond the tire before the freed sheet bends back upright.
		var wrap := acos(.048/.173)
		var arc := minf(run/PAPER_RADIUS,wrap)
		exit = PLATEN_CENTER+Vector3(x,PAPER_RADIUS*sin(arc),PAPER_RADIUS*cos(arc))
		run = maxf(0.,run-arc*PAPER_RADIUS)
		var tangent := PI*.5-wrap
		var straight := minf(.054+.13*smoothstep(.35,1.,bail_position()),run)
		exit += Vector3(0,sin(tangent),-cos(tangent))*straight
		run -= straight
		var ease := minf(run,.145)
		var rate := (PI*.5-tangent)/.145
		if rate > .00001:
			exit += Vector3(0,cos(tangent)-cos(tangent+ease*rate),sin(tangent)-sin(tangent+ease*rate))/rate
		else:
			exit.y += ease
		run -= ease
	var curve := preload("res://machines/PaperGravity.gd").arc(run,launch,curvature)
	var point := exit+Vector3(0.,curve.x,-curve.y)
	# Transverse stiffness distributes the narrow central rest's support
	# across the sheet. Both ends pass it on the operator side, with the
	# emerging leaf in front of the incoming one.
	var support_face := 1.284 if rear else 1.263
	var rest_weight := smoothstep(0.,1.,support_travel)*(1.-.16*smoothstep(.07,1.12,absf(x)))
	if rest_weight>0.:
		# First point where the hanging strip reaches the support face.
		var contact_angle := asin(clampf(sin(launch)-curvature*(support_face+exit.z),-1.,1.))
		var contact_run := (launch-contact_angle)/curvature
		if run>contact_run:
			var contact_y := exit.y+(cos(contact_angle)-cos(launch))/curvature
			var tip := 1.22+1.28+1.17*clampf(support_travel-1.,0.,1.)
			if contact_y>=1.22 and contact_y<=tip:
				var rise := minf(run-contact_run,tip-contact_y)
				var beyond := preload("res://machines/PaperGravity.gd").arc(run-contact_run-rise,1.55,curvature)
				point=point.lerp(Vector3(x,contact_y+rise+beyond.x,-support_face-beyond.y),rest_weight)
	return paper_contact(point,rear)

func paper_contact(point: Vector3, rear: bool) -> Vector3:
	# Keep both runs on the platen side of the full rider sweep until
	# above the sprung jaw, including the squeezed position.
	# Both leaves stay threaded behind the moving bail. A nearest-point
	# projection alone can send adjacent vertices to opposite sides.
	var center: Vector2 = postcard_flex.roller_center
	if rear and center != Vector2.ZERO and point.y > 1.12:
		var lift := bail_position()
		var limit := center.y - .090
		var approach := smoothstep(1.12,center.x-.05,point.y)
		var depart := 1.-smoothstep(center.x+.05,center.x+.36,point.y)
		var guide := lerpf(-1.152,limit,approach)
		point.z = lerpf(point.z,minf(point.z,guide),depart*smoothstep(.12,.45,lift))
	var back := -point.z
	if absf(point.x) < 1.395 and back > 1.245 and back < 1.49:
		var entry := smoothstep(1.245,1.295,back)
		var leave := 1.-smoothstep(1.425,1.49,back)
		point.y = maxf(point.y,1.12+.302*entry*leave)
	if rear and support_travel>.0 and point.y>1.22:
		var height := (1.28+1.17*clampf(support_travel-1.,0.,1.))*smoothstep(0.,1.,support_travel)
		var reach := smoothstep(0.,.16,height-(point.y-1.22))
		var carry := (1.-smoothstep(.07,.80,absf(point.x)))*reach
		point.z=lerpf(point.z,maxf(point.z,-1.36),carry)
	return point

func _printed_to(half_line: float) -> float:
	var lines := half_line + float(hand_paper.extra_feed) - float(hand_paper.remaining_feed())
	return (float(writer.BASE) + lines * float(writer.LEADING) * .5) * COLUMN_PITCH / float(writer.PITCH)

var sheet_indices := PackedInt32Array()
var rigid_profile := []
var rigid_rows := {}

func _shape_sheet(dims: Vector2i, half_line: float) -> void:
	var units_per_pixel := COLUMN_PITCH / float(writer.PITCH)
	var total_height := dims.y * units_per_pixel
	var width := dims.x * units_per_pixel
	var printed_to := _printed_to(half_line)
	
	var heights: Array[float] = [0.0]
	for step in range(1,33):
		var tail := printed_to+PI*PAPER_RADIUS+.014*step
		if tail > 0 and tail < total_height: heights.append(tail)
	for step in range(1,34):
		var lead := printed_to-.013*step
		if lead > 0 and lead < total_height: heights.append(lead)
	for segment in 25:
		var height := printed_to + PI * PAPER_RADIUS * segment / 24.0
		if height > 0 and height < total_height:
			heights.append(height)
	var contact_height := printed_to + PI * PAPER_RADIUS + 0.78
	if contact_height < total_height and contact_height > 0:
		heights.append(contact_height)
	heights.append(total_height)
	for row in range(1, 36):
		heights.append(total_height * row / 36.0)
	heights.sort()
	# Keep the original triangle winding and smoothing order. Adjacent
	# cells share their sample points, including the postcard deformation.
	var columns := 32
	var rows: Array[float] = [0.0]
	for height in heights:
		if not is_equal_approx(height, rows[-1]):
			rows.append(height)
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var stride := columns+1
	vertices.resize(rows.size()*stride)
	uvs.resize(vertices.size())
	var skew := float(writer.data.paper_skew)
	var side := float(writer.data.paper_side)*COLUMN_PITCH/.025
	var straight: bool = skew == 0. and postcard_flex.pull == Vector3.ZERO and not postcard_flex.has_residue
	# The platen arc, roller nip and guide repeat at the same physical
	# depths across feed steps. Invalidate when the constraints move.
	if straight:
		var profile := [width, side, writer.data.paper, bail_position(), support_travel,
			postcard_flex.roller_center, postcard_flex.rollers]
		if rigid_profile != profile or rigid_rows.size() > 512:
			rigid_rows.clear()
			rigid_profile = profile
	var sources := PackedInt32Array()
	var us := PackedFloat32Array()
	var xs := PackedFloat64Array()
	var groups := {}
	for column in stride:
		var u := float(column)/columns
		us.append(u)
		var x := Vector2((u-.5)*width,0.).x+side
		xs.append(x)
		var radius := smoothstep(.077,.097,postcard_flex.roller_distance(x)) if absf(x)<=1.38 else -1.
		var group := Vector2(minf(absf(x),1.12),radius)
		sources.append(groups.get(group,column))
		if not groups.has(group): groups[group] = column
	for row in rows.size():
		var height := Vector2(0, rows[row]).y
		var depth := -Vector2(0,printed_to-height).y
		var v := height/total_height
		var base := row*stride
		if straight:
			var samples: PackedVector3Array = rigid_rows.get(depth, PackedVector3Array())
			var cached := not samples.is_empty()
			if not cached: samples.resize(stride)
			for column in stride:
				if not cached:
					var source := sources[column]
					if source == column:
						samples[column] = postcard_flex.clear_roller(_surface_point(xs[column],depth))
					else:
						var point := samples[source]
						point.x = xs[column]
						samples[column] = point
				vertices[base+column] = samples[column]
				uvs[base+column] = Vector2(us[column],v)
			if not cached: rigid_rows[depth] = samples
		else:
			for column in stride:
				var u := us[column]
				var uv := Vector2(u,v)
				var flat := Vector2((u-.5)*width, printed_to-height).rotated(skew)
				uvs[base+column] = uv
				vertices[base+column] = postcard_flex.deform(uv, _surface_point(flat.x+side, -flat.y))
	if sheet_indices.size() != (rows.size()-1)*columns*6:
		sheet_indices.clear()
		for row in range(1,rows.size()):
			for column in columns:
				var index := row*stride+column
				var top := index-stride
				sheet_indices.append_array(PackedInt32Array([top, top+1, index+1, top, index+1, index]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = sheet_indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	sheet.mesh = mesh

const Drive = Transfer.Drive

func band_extension(column: float) -> float:
	return (writer.dimensions().x*.5-writer.MARGIN)/float(writer.PITCH)-.5-column

var star: MeshInstance3D
var star_rest: Mesh
var pallets: Array[MeshInstance3D] = []
var pallet_rest: Array[Mesh] = []

func _bend_pallet(index: int, flex: float) -> void:
	var pallet := pallets[index]
	var original := pallet_rest[index]
	if flex <= .0000001:
		if pallet.mesh != original: pallet.mesh = original
		return
	# Flex the nose, leaving the screw, spring stud and heel in place.
	var arrays := original.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var local := pallet.transform
	var tip := -.001 if index==1 else .043
	for i in vertices.size():
		var v := local*vertices[i]
		v.x += smoothstep(tip-.02,tip,v.y)*flex*.12*Transfer.Contact.STEP
		vertices[i] = local.affine_inverse()*v
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var bent := ArrayMesh.new()
	bent.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	bent.surface_set_material(0,original.surface_get_material(0))
	pallet.mesh = bent

# Bend only the active pair of tip edges. The wheel centre and roots
# remain rigid, and the original shared GLB mesh is never modified.
func _bend_tooth(tooth: int, flex: float) -> void:
	if flex <= .0000001:
		if star.mesh != star_rest: star.mesh = star_rest
		return
	var arrays := star_rest.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var angle := Transfer.Contact.STEP
	for i in vertices.size():
		var v := vertices[i]
		if Vector2(v.x,v.y).length() < .12: continue
		if posmod(floori(atan2(v.x,v.y)/angle),Transfer.Contact.COUNT) == tooth:
			vertices[i] = v.rotated(Vector3.FORWARD,flex*angle)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var bent := ArrayMesh.new()
	bent.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	bent.surface_set_material(0,star_rest.surface_get_material(0))
	star.mesh = bent

func _place_column(column: float, pinion_offset := 0., impact := {}) -> void:
	var flex := float(impact.get("tooth_flex",0.))
	var deflection := float(impact.get("dog_flex",0.))
	_bend_tooth(impact.get("tooth",-1),flex)
	pinion_offset += flex+deflection-float(impact.get("gap",0.))
	var loaded := int(impact.get("receiving",false))
	for index in 2:
		_bend_pallet(index,deflection if index == loaded else 0.)
	var travel := band_extension(column)*COLUMN_PITCH
	_offset_pivot(&"HildaCarriage", Vector3.RIGHT * travel)
	# Pinion pitch radius = 20 rack teeth per revolution. The drawband
	# shortens against its fixed drum as the carriage anchor moves left.
	var wheel: Node3D = pivots[&"HildaEscapeWheel"]
	wheel.transform = rest[&"HildaEscapeWheel"].rotated_local(Vector3.FORWARD, deg_to_rad(9.38) - (column+pinion_offset) * TAU / 20.0)
	var drum: Node3D = pivots[&"HildaDrawDrum"]
	drum.transform = rest[&"HildaDrawDrum"].rotated_local(Vector3.FORWARD, travel / Drive.RADIUS)
	pivots[&"HildaDrawband"].scale.x = (Drive.SPAN + travel) / Drive.SPAN
	if carriage_view and handle_grab not in ["Carriage release", "Return"]: _frame()
	if overview_labels.visible: overview_labels.queue_redraw()

func spacing_detent() -> int:
	if writer.data.free_platen: return 3
	return clampi(roundi((float(writer.data.spacing)-1.0)*2.0), 0, 2)

func _set_return(depth: float) -> void:
	var id := &"HildaReturnLever"
	if pivots.has(id):
		pivots[id].transform = (rest[id] as Transform3D).rotated_local(Vector3.UP, RETURN_SWING * depth)

func _feed_pose(half: float, platen_half: float) -> void:
	var dims: Vector2i = writer.dimensions()
	var shape := Vector3(dims.x, dims.y, half)
	if shape != paper_shape:
		paper_shape = shape
		_shape_sheet(dims, half)
	# Match tangential travel of the cylinder to the arc length of the fed sheet.
	var half_pitch := 0.5 * float(writer.LEADING) * COLUMN_PITCH / float(writer.PITCH)
	_rotate_pivot(&"HildaPlatenRoll", -platen_half * half_pitch / PAPER_RADIUS)
	if ratchet:
		# Cancel the platen's accumulated register correction on the toothed wheel.
		var offset:float = writer.data.platen_half - writer.data.ratchet_half
		ratchet.transform = Transform3D(Basis(Vector3.RIGHT,offset*half_pitch/PAPER_RADIUS),Vector3.ZERO)*ratchet_home

func sync() -> void:
	if not model or not writer:
		return
	_sync_ribbon()
	hand_paper.sync()
	sheet.visible = bool(writer.data.get("sheet_loaded", true))
	if last_texture != writer.texture:
		last_texture = writer.texture
		sheet_material.set_shader_parameter("page", last_texture)
	var detent := spacing_detent()
	if detent != selected_detent:
		selected_detent = detent
		_rotate_pivot(&"HildaLineSpacingSelector", -SELECTOR_STEP * detent)
	_pose_margin_stops()
	_pose_bail()
	if postcard_raster != writer.raster:
		if handle_grab == MOUNTED_POSTCARD: handle_grab = ""
		postcard_raster = writer.raster
		postcard_flex.reset()
		paper_shape = Vector3(-1,-1,-1)
	if sheet.visible:
		if postcard_flex.refresh():
			paper_shape = Vector3(-1,-1,-1)
		writer.postcard_registration = postcard_flex.registration()
	else:
		writer.postcard_registration = Vector2.ZERO
	if queue.is_empty():
		if grabbed_key != "backspace":
			_pose_dogs(correcting_space, correcting_space)
			_place_column(writer.carriage_column() + return_pull.fraction)
		_feed_pose(float(writer.data.half), float(writer.data.platen_half))
		_set_return(return_preload)
		_sync_lodged_bars()

func _sync_lodged_bars() -> void:
	if not writer.data.jammed:
		for label in lodged_depths:
			_pose_train(label, 0.0)
		lodged_depths.clear()
		return
	if lodged_depths.is_empty():
		for index in range(writer.data.events.size() - 1, -1, -1):
			var label := str(writer.data.events[index].key)
			if actions.has(label) and not lodged_depths.has(label):
				lodged_depths[label] = 0.78 if lodged_depths.is_empty() else 0.85
				if lodged_depths.size() == 2:
					break
	for label in lodged_depths:
		var depth := float(lodged_depths[label])
		_pose_train(label, pow(depth, 1.5))

func _pose_train(label: String, bar_depth: float) -> void:
	if actions.has(label):
		var action: Array = actions[label]
		_rotate_pivot(action[2], -2.54 * bar_depth)
		linkage.close_train(label, rest)

func strike(event: Dictionary, on_contact: Callable) -> void:
	if event.is_empty():
		return
	queue.append({"event": event, "callback": on_contact, "made_contact": false,
		"target_col": float(event.get("target_col",writer.carriage_column())),
		"half":float(writer.data.half), "platen":float(writer.data.platen_half)})
	if queue.size() == 1:
		elapsed = 0.0
		if event.key == grabbed_key and print_grab.tripped and print_grab.moved:
			var duration := clampf(float(event.get("motion_duration", 0.105)), 0.055, 0.2)
			elapsed = duration * CONTACT_PHASE * 0.9
		_place_column(float(event.col))

func ribbon_contact_shift_mm() -> float:
	return ribbon_pull.contact_shift_mm() if ribbon_route.installed() else 0.

func space_advance(from_column: int) -> void:
	# Spaces use the escapement but do not lift the ribbon or strike the page.
	strike({"key":"Space", "col":from_column, "shift":shift_held,
		"motion_duration":0.085}, Callable())

func carriage_motion(kind: String, from_col: float, from_half: float, from_platen: float) -> void:
	if kind == "backspace" and grabbed_key == "backspace" and print_grab.tripped: return
	if kind not in ["return", "platen", "tab_clear_all"] and not tab_pivots.has(kind): return
	var to_col := float(writer.data.col)
	var to_half := float(writer.data.half)
	var to_platen := float(writer.data.platen_half)
	# A long return takes longer than a standalone line feed. Store both ends so
	# a following keystroke or second return can't move the goal mid-stroke.
	var duration := 0.23 + minf(absf(from_col-to_col)*0.005, 0.36) if kind == "return" else 0.075
	if kind == "tab":
		duration = .08 + Drive.SECONDS * Drive.tab_time(maxf(0.,to_col-from_col),band_extension(from_col))
	elif kind in ["tab_set", "tab_clear", "tab_clear_all", "backspace"]:
		duration = 0.11
	var event := {"key":kind, "col":from_col, "motion_duration":duration}
	var stroke := {"event":event, "callback":Callable(), "made_contact":true,
		"half":from_half, "platen":from_platen, "to_half":to_half, "to_platen":to_platen,
		"to_col":to_col, "preload":return_preload}
	return_preload = 0.0
	# Knob drags emit small values at pointer speed. Update their current target
	# in place so the mechanism follows the hand without building up lag.
	if kind == "platen" and queue.size() == 1 and queue[0].event.key == "platen":
		stroke.half = paper_shape.z
		stroke.platen = lerpf(queue[0].platen, queue[0].to_platen,
			smoothstep(0, 1, elapsed / float(queue[0].event.motion_duration)))
		queue[0] = stroke
		elapsed = 0.0
		return
	queue.append(stroke)
	if queue.size() == 1:
		elapsed = 0.0
		_place_column(from_col)
		_feed_pose(from_half, from_platen)

func _contact(stroke: Dictionary) -> void:
	if stroke.made_contact:
		return
	if actions.has(str(stroke.event.key)) and not stroke.event.get("jam", false):
		replay_stroke = stroke.duplicate(true)
		replay_stroke.callback = Callable()
		replay_stroke.made_contact = true
		replay_sheet = writer.raster
	stroke.made_contact = true
	var callback: Callable = stroke.callback
	if callback.is_valid():
		callback.call()

func replay_last() -> void:
	if replay_stroke.is_empty() or not queue.is_empty() or replay_sheet != writer.raster:
		return
	if not handle_grab.is_empty() or not grabbed_key.is_empty() or writer.data.jammed:
		return
	queue.append(replay_stroke.duplicate(true))
	elapsed = 0.0
	_place_column(replay_stroke.event.col)
	_feed_pose(replay_stroke.half, replay_stroke.platen)

func flush() -> void:
	if return_pull.active:
		handle_grab = ""
		return_pull.finish(false)
	return_pull.fraction = 0.0
	# Scene switches and saves may occur while the slug is still in flight.
	for stroke in queue:
		if stroke.has("correct_to"): correcting_space = float(stroke.correct_to)
		_contact(stroke)
	queue.clear()
	elapsed = 0.0
	return_preload = 0.0
	tab_held = ""
	_backspace_pose(0, 0, false)
	_rotate_pivot(&"HildaTabClearAll", 0.0)
	_pose(posed_key, 0.0, 0.0, "")
	sync()

func _pose(label: String, key_depth: float, bar_depth: float, ink: String) -> void:
	if linkage_view and (actions.has(label) or label == "Space"):
		show_action_trace(label)
	var space_depth := maxf(correcting_space, key_depth if label == "Space" else 0.0)
	_rotate_pivot(&"HildaSpaceTrip", space_depth * 0.065)
	_rotate_pivot(&"HildaUniversalBar", maxf(smoothstep(0.53, 1.0, key_depth), correcting_space) * 0.052)
	if spacebar:
		var displacement := Vector3.DOWN * (0.065 * space_depth)
		spacebar.transform = spacebar_rest.translated(displacement)
	if label != posed_key:
		for id in actions.get(posed_key, []):
			pivots[id].transform = rest[id]
		linkage.close_train(posed_key, rest)
		posed_key = label
	_pose_train(label, bar_depth)
	# The guide lifts the selected ribbon band into the print line while
	# both spool ends of the ribbon stay at the same height.
	var lift := (0.122 if ink == "Red" else 0.070) * smoothstep(0.10, 0.81, key_depth) if actions.has(label) and ink != "Stencil" else 0.0
	ribbon_pull.lift = lift
	ribbon_pull.draw()
	for mount in ribbon_forks:
		mount.fork.position = mount.home + Vector3.UP * lift

func set_correcting_space(depth: float, from_column: float, target_column: float) -> void:
	var event := {"key":"Space", "col":from_column, "motion_duration":0.065}
	queue.append({"event":event, "callback":Callable(), "made_contact":true,
		"correct_to":depth, "to_col":target_column, "half":float(writer.data.half),
		"platen":float(writer.data.platen_half), "to_half":float(writer.data.half),
		"to_platen":float(writer.data.platen_half)})
	if queue.size() == 1:
		elapsed = 0.0
		_place_column(from_column)

var previous_release := 0.0
var previous_receive := 0.0

func _pose_dogs(release: float, receive: float, reset_fraction := 0., lock := "auto") -> void:
	# Manual controls supply angles only. A driven stroke also supplies
	# the actual load-bearing face, including the free flight between stops.
	var last_phase := escape_phase
	escape_phase = "Holding dog"
	if receive >= 0.999:
		escape_phase = "Receiving dog" if release >= 0.999 else ("Holding dog returning" if release < previous_release else "Holding dog releasing")
	elif receive > 0.001:
		escape_phase = "Receiving dog entering" if receive >= previous_receive else "Receiving dog releasing"
	if lock != "auto":
		escape_phase = lock+" dog" if lock != "" else "Wheel free"
	if last_phase != escape_phase:
		escapement_phase_changed.emit(escape_phase)
	if lock == "auto":
		escape_labels.active_parts = {"HildaHoldingDog":release < .001, "HildaReceivingDog":receive >= .999}
	else:
		escape_labels.active_parts = {"HildaHoldingDog":lock == "Holding","HildaReceivingDog":lock == "Receiving"}
	if escapement_view: escape_labels.queue_redraw()
	previous_release = release
	previous_receive = receive
	# Both pallets share a transverse trunnion. The loose pallet is free
	# to reset on its shoulder screw only once clear of the starwheel.
	var stroke := .4*receive + .6*release
	_rotate_pivot(&"HildaRocker", .42*stroke)
	var loose: Node3D = pivots.HildaHoldingDog
	# Fit the screw angle to the flank as the trunnion rocks. A smoothstep
	# here leaves the nose behind during a late catch. The quadratic fits
	# the zero-reset seat over 0..0.4, then fades out before neutral.
	var seat := (.1208-.1376*stroke+.097*stroke*stroke)*(1.-smoothstep(.4,Transfer.NEUTRAL,stroke))*(1.-reset_fraction)
	loose.transform = rest.HildaHoldingDog.rotated_local(Vector3.BACK, .4085*(reset_fraction+seat))
	var rocker: Node3D = pivots.HildaRocker
	_span_spring(&"HildaDogSpring",rest.HildaDogSpring.origin,loose.transform*Vector3(.006,.020,.026),.062)
	_span_spring(&"HildaRockerSpring",rocker.transform*Vector3(-.023,-.034,-.031),Vector3(.247,.316,-1.003),.029)

func _span_spring(id: StringName, start: Vector3, end: Vector3, length: float):
	var span := end-start
	var axis := span.normalized()
	var side := Vector3.UP.cross(axis).normalized()
	pivots[id].transform = Transform3D(Basis(span/length,axis.cross(side),side),start)

func _shift(shifted: bool, delta: float) -> void:
	var target := float(shifted)
	if shift_drag >= 0.0 and not shift_held and not writer.data.locked:
		target = shift_drag
	if shift_depth == target: return
	shift_depth = move_toward(shift_depth, target, delta * 42.0)
	_offset_pivot(&"HildaShiftBasket", Vector3.DOWN * shift_depth * 0.026)
	_rotate_pivot(&"HildaLeftShift", shift_depth * 0.07)
	_rotate_pivot(&"HildaRightShift", shift_depth * 0.07)
	linkage.sync_basket(rest)

signal inspection_pause_changed(paused: bool)
var inspection_paused := false:
	set(paused):
		if inspection_paused == paused:
			return
		inspection_paused = paused
		inspection_pause_changed.emit(paused)
var inspection_rate := 1.0
var stepping_action := false

func step_action() -> void:
	if not linkage_view or not inspection_paused or queue.is_empty():
		return
	var event: Dictionary = queue[0].event
	var duration := float(event.get("motion_duration", 0.105))
	if not queue[0].has("to_col"):
		duration = clampf(duration, 0.055, 0.20)
	stepping_action = true
	_advance_action(minf(duration / 32.0, maxf(0.0, duration - elapsed)))
	stepping_action = false

func _process(delta: float) -> void:
	if not model or not writer:
		return
	if handle_grab == INSTALLED_RIBBON and (cover_depth < .58 or not cover_open or not ribbon_route.installed()):
		_end_handle(true)
	if bail_time < BAIL_SECONDS:
		bail_time = minf(BAIL_SECONDS,bail_time+delta)
		if bail_sheet != writer.raster or bail_target != float(writer.data.bail_lift):
			bail_time = BAIL_SECONDS
		if bail_time >= BAIL_SECONDS: bail_sheet = null
		_pose_bail()
		if sheet.visible:
			postcard_flex.refresh()
			_shape_sheet(writer.dimensions(),paper_shape.z)
	ribbon_pull.tick(delta)
	return_pull.tick(delta)
	if sheet.visible and postcard_flex.update(delta):
		_shape_sheet(writer.dimensions(),float(writer.data.half))
		writer.postcard_registration = postcard_flex.registration()
	if _is_bail_handle(handle_grab) and writer.raster != bail_grab_raster:
		_end_handle(true)
	_rotate_pivot(&"HildaShiftLock", 0.06 if writer.data.locked else 0.0)
	if handle_grab not in ["Rest hinge","Rest slide"] and support_travel != float(support_setting):
		var contact_before := support_travel
		support_travel = move_toward(support_travel, float(support_setting), delta * 3.0)
		_pose_support()
		if contact_before != support_travel:
			_shape_sheet(writer.dimensions(), paper_shape.z)
	if pivots.has(&"HildaRibbonCover") and handle_grab != COVER_HANDLE and cover_depth != float(cover_open):
		_pose_cover(move_toward(cover_depth, float(cover_open), delta * 3.5))
	if linkage_view and inspection_paused:
		return
	_advance_action(delta * inspection_rate if linkage_view else delta)

func _advance_action(delta: float) -> void:
	if queue.is_empty():
		_shift(shift_held or bool(writer.data.get("locked", false)) or (not grabbed_key.is_empty() and grabbed_shift), delta)
		return
	var remaining := delta
	var finished_return := false
	while not queue.is_empty():
		var stroke: Dictionary = queue[0]
		var event: Dictionary = stroke.event
		var service := stroke.has("to_col")
		var duration := float(event.motion_duration) if service else clampf(float(event.get("motion_duration", 0.105)), 0.055, 0.2)
		# A waiting key can start as soon as the previous stroke settles.
		# Keep the approach, service motions and inspection at their own rates.
		var recovering: bool = not service and stroke.made_contact and not event.get("jam", false)
		var rate := 2.5 if recovering and queue.size() > 1 and not linkage_view else 1.0
		var step := minf(remaining, (duration - elapsed)/rate)
		elapsed += step*rate
		remaining -= step
		var phase := minf(elapsed / duration, 1.0)
		var label := str(event.key)
		finished_return = label == "return"
		if service:
			var progress := smoothstep(0.0, 1.0, phase)
			var feed := progress
			if stroke.has("correct_to"):
				var pressing := float(stroke.correct_to) > 0.5
				var depth := progress if pressing else 1.0 - progress
				correcting_space = depth
				_pose("Space", depth, 0.0, "")
				var release := smoothstep(0.35, 0.58, depth)
				var receive := smoothstep(0.10, 0.35, depth)
				_pose_dogs(release, receive)
				progress = smoothstep(0.58, 0.9, depth) if pressing else 1.0 - smoothstep(0.0, 0.24, depth)
			elif label == "backspace":
				progress = smoothstep(0.14, 0.65, phase)
				var depth := smoothstep(0, 0.65, phase) * (1.0 - smoothstep(0.68, 1, phase))
				_backspace_pose(depth, progress * (1.0 - smoothstep(0.68, 1, phase)), progress >= 1.0)
			elif tab_pivots.has(label):
				var depression := smoothstep(0.0, 0.2, phase) * (1.0 - smoothstep(0.79, 1.0, phase))
				_tab_pose(label, depression)
				# The rack runs free until the selected stop catches the carriage.
				if label == "tab" and stroke.to_col > event.col:
					var run := maxf(0.,elapsed-.04)/Drive.SECONDS
					progress = minf(1.,Drive.tab_distance(run,band_extension(event.col))/(stroke.to_col-event.col))
				else:
					progress = smoothstep(.17,.86,phase)
			elif label == "tab_clear_all":
				var depth := smoothstep(0.0, 0.25, phase) * (1.0 - smoothstep(0.65, 1.0, phase))
				_rotate_pivot(&"HildaTabClearAll", depth * 0.32)
			elif label == "return":
				# The lever indexes the paper first, then pushes the carriage
				# into the left stop. Its spring restores the handle on release.
				var swing := lerpf(stroke.preload, 1.0, smoothstep(0.0, 0.25, phase)) * (1.0-smoothstep(0.77,1.0,phase))
				_set_return(swing)
				feed = smoothstep(0.04, 0.31, phase)
				progress = smoothstep(0.14, 0.86, phase)
			_feed_pose(lerpf(stroke.half, stroke.to_half, feed), lerpf(stroke.platen, stroke.to_platen, feed))
			var column := lerpf(event.col, stroke.to_col, progress)
			var play := 0.
			if label in ["return","backspace"] and event.col > stroke.to_col:
				var end := .86 if label == "return" else .65
				var settle := smoothstep(end,end+.1,phase)
				column -= Transfer.RACK_PLAY*progress*(1.-settle)
				play = Transfer.reverse_offset(event.col-column,settle)
			_place_column(column,play)
			if phase < 1.0: break
			elapsed = 0.0
			queue.pop_front()
			continue
		_feed_pose(stroke.half, stroke.platen)
		var ink := str(event.get("ink", "Black"))
		_shift(bool(event.get("shift", false)), step)
		if phase >= CONTACT_PHASE and not stroke.made_contact:
			# A long display frame can cross contact and rebound together. The
			# callback must still see the selected slug at its printing position.
			_pose(label, 0.78 if event.get("jam", false) else 1.0, 0.69 if event.get("jam", false) else 1.0, ink)
			_place_column(float(event.col))
			_contact(stroke)
		var depth := smoothstep(0.0, CONTACT_PHASE, phase) if phase < CONTACT_PHASE else 1.0 - smoothstep(CONTACT_PHASE, 0.93, phase)
		var bar := pow(depth, 1.5) if phase < CONTACT_PHASE else pow(depth, 2)
		if event.get("jam", false):
			depth = minf(smoothstep(0.0, CONTACT_PHASE, phase), 0.78)
			bar = pow(depth, 1.5)
		_pose(label, depth, bar, ink)
		var transfer := not is_equal_approx(float(event.col), float(stroke.target_col)) and not bool(event.get("jam",false))
		var fraction := 0.
		var catch_pose := {}
		if transfer:
			catch_pose = Transfer.sample(phase,1.,0.,1.,1.,band_extension(event.col),1.,Transfer.PLAY,event.col)
			fraction = catch_pose.travel
			_pose_dogs(maxf(catch_pose.release, correcting_space), maxf(catch_pose.receive, correcting_space), catch_pose.reset, catch_pose.lock)
		else:
			_pose_dogs(correcting_space, correcting_space)
		_place_column(lerpf(float(event.col), float(stroke.target_col), fraction),0.,catch_pose)
		if phase < 1.0:
			break
		elapsed = 0.0
		queue.pop_front()
	if queue.is_empty():
		_shift(shift_held or bool(writer.data.get("locked", false)), remaining)
		if finished_return:
			# The return has already posed the lever, carriage and platen.
			# Settle the dogs without resampling the sheet or ribbon again.
			_pose_dogs(correcting_space, correcting_space)
			_sync_lodged_bars()
		else:
			sync()

func pointer_ray(at: Vector2) -> Vector3:
	return preload("res://machines/ReadingLens.gd").screen_ray(camera,at)

func _pick(pointer: Vector2, include_handles: bool) -> Dictionary:
	var at := pointer * Vector2(view.size) / size.max(Vector2.ONE)
	var origin := camera.project_ray_origin(at)
	var direction := pointer_ray(at)
	var nearest := INF
	var picked := {}
	var domains := [caps, control_meshes] if include_handles else [caps]
	if include_handles and (cover_depth > 0.58 or linkage_view):
		domains.append(action_meshes)
	for domain in domains:
		for label in domain:
			if label == "Released sheet" and not writer.data.paper_loose: continue
			if (RIBBON_PARTS.has(label) or label in ["Ribbon vibrator","Ribbon leader","Left guide","Right guide"]) and label != "Ribbon selector" and cover_depth < 0.58: continue
			var meshes: Array = domain[label] if domain[label] is Array else [domain[label]]
			for mesh: MeshInstance3D in meshes:
				var world_hit = _ray_hit(mesh, origin, direction)
				if world_hit == null: continue
				var distance_squared := origin.distance_squared_to(world_hit)
				if distance_squared < nearest:
					nearest = distance_squared
					picked = {"label":label, "point":world_hit, "mesh":mesh}
	if include_handles and return_arm and picked.get("label", "") in ["", COVER_HANDLE]:
		# The long arm crosses in front of the knob and ribbon. Let those win.
		var arm_hit = _ray_hit(return_arm, origin, direction)
		if arm_hit != null and origin.distance_squared_to(arm_hit) < nearest:
			nearest = origin.distance_squared_to(arm_hit)
			picked = {"label":"Return", "point":arm_hit, "mesh":return_arm}
	if include_handles:
		var ribbon_hit: Dictionary = ribbon_pull.pick(origin,direction,nearest)
		if not ribbon_hit.is_empty():
			nearest = origin.distance_squared_to(ribbon_hit.point)
			picked = ribbon_hit
			picked.label = INSTALLED_RIBBON
	if include_handles and _can_bend_postcard() and (sheet.layers & camera.cull_mask) != 0:
		var contact: Dictionary = postcard_pointer.hit(sheet,origin,direction)
		if not contact.is_empty() and origin.distance_squared_to(contact.point) < nearest:
			for barrier in pick_barriers:
				var occluder = _ray_hit(barrier,origin,direction)
				if occluder != null and origin.distance_squared_to(occluder) + .000001 < origin.distance_squared_to(contact.point):
					return picked
			contact.label = MOUNTED_POSTCARD
			return contact
	if not picked.is_empty() and str(picked.label).begins_with("Action "):
		for barrier in pick_barriers + [sheet]:
			var hit = _ray_hit(barrier, origin, direction)
			if hit != null and origin.distance_squared_to(hit) + 0.000001 < nearest:
				return {}
	return picked

func _can_bend_postcard() -> bool:
	return sheet.visible and not writer.data.paper_loose

func _reseat_sheet(pointer: Vector2) -> bool:
	if not sheet.visible: return false
	var at := pointer * Vector2(view.size) / size.max(Vector2.ONE)
	var origin := camera.project_ray_origin(at)
	var direction := pointer_ray(at)
	var point = _ray_hit(sheet,origin,direction)
	if point == null: return false
	for barrier in pick_barriers:
		var occluder = _ray_hit(barrier,origin,direction)
		if occluder != null and origin.distance_squared_to(occluder) + .000001 < origin.distance_squared_to(point):
			return false
	return straighten_sheet()

func straighten_sheet() -> bool:
	if not sheet.visible: return false
	writer.data.paper_side=clampf(hand_paper.fence_stop(),-.8,.8)
	writer.data.paper_skew=0.
	writer.data.erase("postcard_flex")
	postcard_flex.reset()
	writer.postcard_registration=Vector2.ZERO
	paper_shape=Vector3(-1,-1,-1)
	carriage_controls_changed.emit()
	return true

func _begin_postcard(picked: Dictionary, position: Vector2) -> void:
	flush()
	handle_grab = MOUNTED_POSTCARD
	grab_start = position
	grab_moved = false
	postcard_pointer.arm(camera,picked)

func _drag_postcard(position: Vector2) -> void:
	if not _can_bend_postcard() or writer.raster != postcard_raster:
		_end_handle(true)
		return
	if not grab_moved:
		if position.distance_to(grab_start) <= 4.: return
		grab_moved = true
		postcard_flex.begin(postcard_pointer.grip)
	var scale := Vector2(view.size) / size.max(Vector2.ONE)
	var pull: Vector3 = postcard_pointer.pull(camera,grab_start*scale,position*scale)
	postcard_flex.drag(sheet.global_basis.inverse()*pull)
	writer.postcard_registration = postcard_flex.registration()

func _ray_hit(mesh: MeshInstance3D, origin: Vector3, direction: Vector3) -> Variant:
	if not mesh.mesh or not mesh.is_visible_in_tree() or (mesh.layers & camera.cull_mask) == 0:
		return null
	var inverse := mesh.global_transform.affine_inverse()
	var local_origin := inverse * origin
	var local_direction := inverse.basis * direction
	var hit = mesh.get_aabb().grow(0.003).intersects_ray(local_origin, local_direction)
	if hit == null:
		return null
	var faces: PackedVector3Array = handle_faces.get(mesh, PackedVector3Array())
	if mesh == sheet:
		faces = mesh.mesh.get_faces()
	if faces.is_empty():
		return mesh.global_transform * Vector3(hit)
	# Curved and swept controls can enclose substantial empty space in the AABB.
	var closest := INF
	var world_hit = null
	for i in range(0, faces.size(), 3):
		var contact = Geometry3D.ray_intersects_triangle(local_origin, local_direction, faces[i], faces[i + 1], faces[i + 2])
		if contact != null and local_origin.distance_squared_to(contact) < closest:
			closest = local_origin.distance_squared_to(contact)
			world_hit = mesh.global_transform * Vector3(contact)
	return world_hit

func _hit_key(pointer: Vector2) -> String:
	return str(_pick(pointer, false).get("label", ""))

func _screen_direction(point:Vector3, delta:Vector3) -> Vector2:
	return (camera.unproject_position(point+delta)-camera.unproject_position(point))*size/Vector2(view.size).max(Vector2.ONE)

func _begin_bail_handle(label: String, hit: Vector3) -> void:
	bail_grab_raster = writer.raster
	bail_grab_value = bail_position() if label == PAPER_BAIL else float(writer.data[BAIL_ROLLERS[label]])
	bail_grab_path.clear()
	var hinge: Node3D = pivots[BAIL_PIVOT]
	var local_hit := hinge.to_local(hit)
	var rest_world: Transform3D = hinge.get_parent().global_transform * rest[BAIL_PIVOT]
	var span := hinge.global_basis.x * (BAIL_RAIL.y - BAIL_RAIL.x)
	for sample in range(17):
		var fraction := float(sample) / 16.0
		var point := rest_world * local_hit.rotated(Vector3.RIGHT, BAIL_SWING * fraction) if label == PAPER_BAIL \
			else hit + span * (fraction - bail_grab_value)
		bail_grab_path.append(_screen_direction(hit, point - hit))

func _drag_bail_handle(offset: Vector2) -> void:
	if writer.raster != bail_grab_raster:
		_end_handle(true)
		return
	var closest := INF
	var value := bail_grab_value
	var segments := bail_grab_path.size() - 1
	for i in segments:
		var start := bail_grab_path[i]
		var edge := bail_grab_path[i + 1] - start
		if edge.length_squared() < 0.01: continue
		var fraction := clampf((offset - start).dot(edge) / edge.length_squared(), 0.0, 1.0)
		var distance := offset.distance_squared_to(start + fraction * edge)
		if distance < closest:
			closest = distance
			value = (i + fraction) / segments
	_set_bail_value(handle_grab, value)

func _pull_registration():
	flush()
	registration_pulled = true
	if left_knob: left_knob.position = knob_home + Vector3.LEFT*0.065

func release_registration():
	if registration_pulled:
		registration_pulled = false
		handle_grab = ""
		if left_knob: left_knob.position = knob_home

func _begin_handle(label:String, position:Vector2, hit:Vector3, pull:=false) -> void:
	if label in ["Carriage release", "Margin left", "Margin right", "Return"]:
		flush()
	handle_grab = label
	grab_start = position
	grab_start_feed = float(writer.data.platen_half)
	grab_start_detent = spacing_detent()
	grab_moved = false
	if hand_paper.HINTS.has(label):
		hand_paper.begin(label,hit)
		return
	if label == "Ribbon leader":
		flush()
		ribbon_route.begin()
		return
	if RIBBON_PARTS.has(label) or label in ["Ribbon vibrator","Left guide","Right guide"]:
		flush()
		if label.ends_with("spool"):
			var seated: bool = writer.data.get("spool_"+label.get_slice(" ",0),true)
			spool_grab_fraction = 0.0 if seated else 1.0
			spool_grab_path.clear()
			var part:Node3D = ribbon_parts[label].part
			var offset := hit - part.global_position
			for sample in range(33):
				var point:Vector3 = part.get_parent().to_global(_spool_point(label, sample/32.0))
				spool_grab_path.append(camera.unproject_position(point + offset) * size / Vector2(view.size))
		return
	if _is_bail_handle(label):
		_begin_bail_handle(label, hit)
		return
	pull_axis = _screen_direction(hit,Vector3.LEFT*0.065).normalized() if label=="Left knob" else Vector2.ZERO
	if label=="Left knob" and pull: _pull_registration()
	var step := Vector2.UP*12.0
	if label == COVER_HANDLE:
		cover_grab_depth = cover_depth
		var cover: Node3D = pivots[&"HildaRibbonCover"]
		var pivot := cover.to_global(cover_hinge)
		var axis := cover.global_basis.x.normalized()
		step = _screen_direction(hit, -axis.cross(hit - pivot) * 0.82)
	elif label.ends_with("knob") and pivots.has(&"HildaPlatenRoll"):
		var radial:Vector3 = hit - pivots[&"HildaPlatenRoll"].global_position
		radial.x = 0.0
		var tangent := Vector3.LEFT.cross(radial).normalized()
		step = _screen_direction(hit,tangent*0.5*float(writer.LEADING)*COLUMN_PITCH/float(writer.PITCH))
	elif label == "Return":
		return_pull.begin(hit)
		return_grabbed.emit()
		return
	elif label == "Spacing":
		step = _screen_direction(hit,Vector3.FORWARD*0.12)
	elif label == "Carriage release":
		carriage_grab_column = writer.carriage_column()
		carriage_grab_bypass = writer.data.margin_released
		_update_carriage_release()
		step = _screen_direction(hit, Vector3.LEFT * COLUMN_PITCH)
	elif label in ["Margin left", "Margin right"]:
		var side := label.get_slice(" ",1)
		margin_grab_column = float(writer.data[side])
		margin_preview = margin_grab_column
		_pose_margin_stops()
		step = _screen_direction(hit, Vector3.RIGHT * COLUMN_PITCH)
	elif label == "Margin release":
		_update_margin_release()
	elif label in ["Shift left", "Shift right"]:
		shift_started_locked = writer.data.locked
		carriage_control_requested.emit("shift_"+label.get_slice(" ",1),1.0)
		step = _screen_direction(hit, Vector3.DOWN * 0.065)
	elif label == "Shift Lock":
		carriage_control_requested.emit("shift_lock",1.0)
	elif label == "Clear all tabs":
		carriage_control_requested.emit("tab_clear_all",1.0)
	grab_axis = step.normalized() if step.length_squared()>0.03 else Vector2.UP
	grab_travel_px = maxf(0.5 if label.begins_with("Margin ") or label == "Carriage release" else 4.0,step.length())

func _drag_handle(position:Vector2) -> void:
	var offset := position-grab_start
	if not grab_moved and offset.length()<4.0: return
	if handle_grab=="Left knob" and not registration_pulled and not grab_moved:
		var outward := offset.dot(pull_axis)
		if outward >= 4.0 and outward > absf(offset.dot(grab_axis))*1.25:
			_pull_registration()
			grab_start = position
			grab_moved = true
			return
	grab_moved = true
	if handle_grab in ["Shift left", "Shift right"]:
		shift_drag = clampf(offset.dot(grab_axis) / maxf(16.0, grab_travel_px), 0.0, 1.0)
		carriage_control_requested.emit("shift_"+handle_grab.get_slice(" ",1), float(shift_drag >= 0.98))
		_shift(shift_held, 1.0)
		return
	if hand_paper.HINTS.has(handle_grab):
		hand_paper.drag(handle_grab,offset)
		return
	if handle_grab == INSTALLED_RIBBON:
		ribbon_pull.drag(grab_start,position)
		return
	if handle_grab == "Ribbon leader":
		ribbon_route.drag(position)
		return
	if RIBBON_PARTS.has(handle_grab) or handle_grab in ["Ribbon vibrator","Left guide","Right guide"]:
		if handle_grab.ends_with("spool"):
			var best := INF
			for i in range(spool_grab_path.size()-1):
				var a := spool_grab_path[i]
				var b := spool_grab_path[i+1]
				var t := clampf((position-a).dot(b-a)/maxf(a.distance_squared_to(b),0.00001),0,1)
				var distance_squared := position.distance_squared_to(a.lerp(b,t))
				if distance_squared < best:
					best = distance_squared
					spool_grab_fraction = (i+t)/32.0
			ribbon_parts[handle_grab].part.position = _spool_point(handle_grab,spool_grab_fraction)
			for run in ribbon_runs: run.web.visible = false
		return
	if _is_bail_handle(handle_grab):
		_drag_bail_handle(offset)
		return
	var amount := offset.dot(grab_axis)/grab_travel_px
	match handle_grab:
		COVER_HANDLE:
			_pose_cover(cover_grab_depth + amount)
		"Left knob", "Right knob":
			var initial := grab_start_feed
			var target := initial + (amount if registration_pulled or writer.data.free_platen else roundf(amount))
			var difference := target-float(writer.data.platen_half)
			if absf(difference)>0.0001: carriage_control_requested.emit("register" if registration_pulled else "platen",difference)
		"Spacing":
			var wanted := clampi(grab_start_detent+roundi(amount),0,3)
			if wanted!=spacing_detent(): carriage_control_requested.emit("spacing",float(wanted))
		"Return":
			return_pull.drag(offset)
		"Carriage release":
			writer.slide_carriage(carriage_grab_column + amount)
			sync()
			carriage_controls_changed.emit()
		"Margin left":
			margin_preview = clampf(margin_grab_column + amount, writer.rail_left(), writer.data.right-1)
			_pose_margin_stops()
		"Margin right":
			margin_preview = clampf(margin_grab_column + amount, writer.data.left+1, writer.rail_right())
			_pose_margin_stops()

func _end_handle(cancel:bool, reverse:bool=false, pin:bool=false) -> void:
	var label := handle_grab
	if registration_pulled:
		if cancel:
			carriage_control_requested.emit("register",grab_start_feed-float(writer.data.platen_half))
		release_registration()
		return
	handle_grab = ""
	if label.is_empty(): return
	if label == MOUNTED_POSTCARD:
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		if grab_moved and writer.raster == postcard_raster:
			postcard_flex.finish(pin,cancel)
			writer.postcard_registration = postcard_flex.registration()
			if not cancel: carriage_controls_changed.emit()
		return
	if label == INSTALLED_RIBBON:
		ribbon_pull.finish(cancel)
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		return
	if hand_paper.HINTS.has(label):
		hand_paper.finish(label,cancel)
		return
	if label == "Ribbon leader":
		ribbon_route.finish(cancel)
		return
	if label in ["Ribbon vibrator","Left guide","Right guide"]: return
	if RIBBON_PARTS.has(label):
		if not cancel:
			if grab_moved and label.ends_with("spool"):
				ribbon_route.seat(label,spool_grab_fraction < 0.5)
				carriage_controls_changed.emit()
			else:
				_operate_ribbon(label, reverse)
		_sync_ribbon()
		return
	if _is_bail_handle(label):
		var same_sheet: bool = writer.raster == bail_grab_raster
		bail_grab_raster = null
		bail_grab_path.clear()
		if same_sheet:
			if cancel and grab_moved:
				_set_bail_value(label, bail_grab_value)
			elif not cancel and not grab_moved and label == PAPER_BAIL:
				_swing_bail()
		return
	match label:
		COVER_HANDLE:
			if not cancel:
				set_cover_open(cover_depth >= 0.5 if grab_moved else not cover_open)
			return
		"Carriage release":
			if cancel:
				writer.slide_carriage(carriage_grab_column)
				writer.data.margin_released = carriage_grab_bypass
			_update_carriage_release()
			return
		"Margin release":
			_update_margin_release()
			return
		"Margin left", "Margin right":
			if not cancel and grab_moved: set_margin_stop(label.get_slice(" ",1),margin_preview)
			_pose_margin_stops()
			return
		"Shift left", "Shift right":
			shift_drag = -1.0
			var command := "shift_" + label.get_slice(" ",1)
			carriage_control_requested.emit(command, 0.0)
			if cancel and shift_started_locked:
				carriage_control_requested.emit("shift_lock", 1.0)
			return
		"Shift Lock", "Clear all tabs":
			return
	if label == "Return":
		return_pull.finish(cancel)
		if not cancel and not grab_moved: carriage_control_requested.emit("return",1.0)
		else: carriage_controls_changed.emit()
		return
	var direction := -1.0 if reverse else 1.0
	if cancel:
		if label.ends_with("knob") and grab_moved:
			var difference := grab_start_feed-float(writer.data.platen_half)
			if not is_zero_approx(difference): carriage_control_requested.emit("platen",difference)
		elif label=="Spacing" and grab_start_detent!=spacing_detent():
			carriage_control_requested.emit("spacing", float(grab_start_detent))
	elif not grab_moved:
		if label=="Spacing": carriage_control_requested.emit("spacing",float(posmod(spacing_detent()+int(direction),4)))
		elif label.ends_with("knob"): carriage_control_requested.emit("platen",direction)

func _get_tooltip(at_position:Vector2) -> String:
	if not model: return ""
	var label:String = _pick(at_position,true).get("label","")
	if label == MOUNTED_POSTCARD: return "Drag to bend the sheet. Ctrl on release keeps the bend. Double-click to reseat it. Right-click cancels a drag."
	if label == INSTALLED_RIBBON: return "Pull gently to unspool a little ribbon. Typing takes up the slack. Right-click to cancel."
	if hand_paper.HINTS.has(label): return hand_paper.HINTS[label]
	if lodged_depths.has(label.trim_prefix("Action ")):
		return "Pull toward rest and release to free the caught bars. Right-click to cancel."
	if label.begins_with("Action "):
		return "Drag the type action · its key, linkage, and typebar move together"
	if RIBBON_PARTS.has(label) or label in ["Ribbon vibrator","Ribbon leader","Left guide","Right guide"]:
		if label == "Ribbon leader": return "Drag the ribbon end to the next guide, fork or spool. Trace back one station to unthread."
		if label.ends_with("guide") or label == "Ribbon vibrator": return "Drop the loose ribbon end here to route the fabric"
		if label == "Ribbon selector": return "Ribbon selector · click for black, stencil or red. Shift-click cycles backward."
		if label.ends_with("spool"): return label + " · click to remove or refit"
		return label + " · engage this take-up spool"
	match label:
		COVER_HANDLE: return "Ribbon cover · drag along its hinge or click to open and close"
		"tab": return "Tab · advance to the next stop"
		"tab_clear": return "Clear the tab stop at this column"
		"tab_set": return "Set a tab stop at this column"
		"backspace": return "Backspace · drag to catch the previous tooth, or click to step back"
		"Return": return "Carriage return · pull right to feed the line, then keep pulling to bring the carriage home. Click for a full return. Right-click to undo a pull."
		"Spacing": return "Line spacing · click to cycle, or drag toward the rear to release"
		"Left knob": return "Drag to turn. Pull outward first, or Ctrl-drag, to adjust the baseline. Release to lock; right-click to undo."
		"Right knob": return "Platen knob · drag to roll paper, click to advance, Shift-click to reverse"
		"Carriage release": return "Carriage release · hold and drag horizontally"
		"Margin release": return "Margin release · hold to type beyond the stop"
		"Margin left", "Margin right": return "Margin stop · hold the sprung jaw and slide along the scale"
		"Shift left", "Shift right": return "Shift · drag down to move the basket or click to release Shift Lock"
		"Shift Lock": return "Shift Lock · click to latch"
		"Clear all tabs": return "Complete clearance · clear every tab stop"
		PAPER_BAIL: return "Paper bail · click to lift or lower, or drag along its hinge sweep"
		"Left bail roller", "Right bail roller": return "Paper bail roller · drag along the rod"
	return "Click to type or drag through the stroke" if caps.has(label) else ""

func _begin_key_grab(picked: Dictionary, pointer: Vector2, shifted: bool) -> void:
	grabbed_key = str(picked.label).trim_prefix("Action ")
	caught_origin = float(lodged_depths.get(grabbed_key, 0.0))
	if writer.data.jammed and caught_origin == 0.0:
		grabbed_key = ""
		return
	grabbed_shift = shifted
	var point: Vector3 = picked.point
	var motion := _screen_direction(point, Vector3.DOWN * 0.065)
	action_path.clear()
	if grabbed_key == "Space":
		print_grab.begin(pointer, motion)
		_trip_key_grab(-1.0)
		return
	if actions.has(grabbed_key) and queue.is_empty():
		var surface: MeshInstance3D = picked.mesh
		var surface_point := surface.to_local(point)
		var ink := str(writer.data.ribbon)
		for sample in 13:
			var depth := sample / 12.0
			_pose(grabbed_key, depth, pow(depth, 1.5), ink)
			action_path.append(_screen_direction(point, surface.to_global(surface_point) - point))
		_pose(grabbed_key, caught_origin, pow(caught_origin, 1.5), ink)
		if caught_origin > 0.0:
			_sync_lodged_bars()
		var span := action_path[-1] - action_path[0]
		if span.length_squared() > 1.0:
			motion = span
		if span.length() < 20.0:
			action_path.clear()
	print_grab.begin(pointer, motion)

func _drag_key(pointer: Vector2) -> void:
	if grabbed_key == "backspace":
		_drag_backspace(pointer)
		return
	if grabbed_key == "Space":
		return
	var physical_depth := -1.0
	if not action_path.is_empty():
		var offset := pointer - print_grab.origin
		var nearest := INF
		for index in action_path.size() - 1:
			var start := action_path[index]
			var end := action_path[index + 1]
			var projected := Geometry2D.get_closest_point_to_segment(offset, start, end)
			var distance := projected.distance_squared_to(offset)
			if distance < nearest:
				nearest = distance
				var segment := end - start
				var fraction := clampf((projected - start).dot(segment) / maxf(segment.length_squared(), 0.0001), 0.0, 1.0)
				physical_depth = (index + fraction) / float(action_path.size() - 1)
	if caught_origin > 0.0 and physical_depth < 0.0:
		physical_depth = caught_origin + (pointer - print_grab.origin).dot(print_grab.axis) / print_grab.pixels
	var depth := print_grab.drag(pointer, physical_depth)
	if caught_origin > 0.0:
		if print_grab.moved:
			depth = minf(depth, caught_origin)
			lodged_depths[grabbed_key] = depth
			_pose_train(grabbed_key, pow(depth, 1.5))
		return
	if print_grab.tripped:
		return
	if depth >= 0.94:
		_trip_key_grab(print_grab.strength())
	elif queue.is_empty():
		_pose(grabbed_key, depth, pow(depth, 1.5), str(writer.data.ribbon))
		# Tilt the receiving dog into the next tooth space while the original
		# tooth is still locked. Reversing the hand motion withdraws it.
		_pose_dogs(correcting_space, maxf(correcting_space, smoothstep(0.65, 0.92, depth)))

func _trip_key_grab(strength: float) -> void:
	print_grab.tripped = true
	if grabbed_key == "Space":
		carriage_control_requested.emit("correcting_space", 1.0)
		return
	printing_key_pressed.emit(grabbed_key, grabbed_shift, strength)
	if grabbed_key == "H":
		key_pressed.emit(grabbed_shift)

func _finish_key_grab(cancelled: bool) -> void:
	if grabbed_key == "backspace":
		grabbed_key = ""
		_backspace_pose(0, 0, false)
		_place_column(writer.carriage_column())
		if not cancelled and not print_grab.moved and not print_grab.tripped:
			carriage_control_requested.emit("backspace", 1.0)
		return
	if grabbed_key == "Space":
		grabbed_key = ""
		grabbed_shift = false
		carriage_control_requested.emit("correcting_space", 0.0)
		return
	if caught_origin > 0.0:
		if not cancelled and print_grab.moved and float(lodged_depths.get(grabbed_key, caught_origin)) < 0.22:
			writer.data.jammed = false
			writer.message = ""
			carriage_controls_changed.emit()
		elif writer.data.jammed:
			lodged_depths[grabbed_key] = caught_origin
		caught_origin = 0.0
		grabbed_key = ""
		grabbed_shift = false
		action_path.clear()
		_sync_lodged_bars()
		return
	if not cancelled and not print_grab.moved and not print_grab.tripped:
		_trip_key_grab(-1.0)
	if queue.is_empty():
		_pose(grabbed_key, 0.0, 0.0, "")
		_pose_dogs(correcting_space, correcting_space)
	grabbed_key = ""
	grabbed_shift = false
	action_path.clear()

func _input(event: InputEvent) -> void:
	if suppress_grab_orbit:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			suppress_grab_orbit = false
		if event is InputEventMouse: get_viewport().set_input_as_handled()
		return
	if handle_grab not in [MOUNTED_POSTCARD,INSTALLED_RIBBON]: return
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var local: Vector2 = make_input_local(event).position
			if handle_grab == MOUNTED_POSTCARD: _drag_postcard(local)
			else: _drag_handle(local)
		else: _end_handle(true)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_end_handle(false,false,event.ctrl_pressed)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_end_handle(true)
		suppress_grab_orbit = true
	elif event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed:
		_end_handle(true)
	else:
		return
	mouse_default_cursor_shape = Control.CURSOR_ARROW if handle_grab.is_empty() else Control.CURSOR_DRAG
	get_viewport().set_input_as_handled()

func _gui_input(event: InputEvent) -> void:
	if not model:
		return
	if suppress_orbit:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			suppress_orbit = false
		accept_event()
		return
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					var picked := _pick(event.position,true)
					var label:String = picked.get("label","")
					if event.double_click and label in ["",MOUNTED_POSTCARD,"Released sheet"] and _reseat_sheet(event.position):
						accept_event()
						return
					if label == "backspace":
						_begin_backspace(event.position, picked.point)
						accept_event()
					elif tab_pivots.has(label):
						tab_held = label
						_tab_pose(tab_playing, tab_depth)
						carriage_control_requested.emit(label, 1.0)
						accept_event()
					elif label == MOUNTED_POSTCARD:
						_begin_postcard(picked,event.position)
						mouse_default_cursor_shape = Control.CURSOR_DRAG
						accept_event()
					elif label == INSTALLED_RIBBON:
						flush()
						handle_grab = label
						grab_start = event.position
						grab_moved = false
						ribbon_pull.begin(picked)
						mouse_default_cursor_shape = Control.CURSOR_DRAG
						accept_event()
					elif control_meshes.has(label):
						hand_paper.shifted = event.shift_pressed
						_begin_handle(label,event.position,picked.point,event.ctrl_pressed)
						accept_event()
					elif not label.is_empty():
						_begin_key_grab(picked, event.position, event.shift_pressed)
						accept_event()
				elif not grabbed_key.is_empty():
					_finish_key_grab(false)
					accept_event()
				elif not tab_held.is_empty():
					tab_held = ""
					_tab_pose(tab_playing, tab_depth)
					accept_event()
				elif not handle_grab.is_empty():
					if handle_grab == "Ribbon leader" and grab_moved: ribbon_route.drag(event.position)
					_end_handle(false,event.shift_pressed,event.ctrl_pressed)
					accept_event()
			MOUSE_BUTTON_RIGHT:
				if event.pressed and (not handle_grab.is_empty() or not grabbed_key.is_empty()):
					if not grabbed_key.is_empty():
						_finish_key_grab(true)
					if not handle_grab.is_empty():
						_end_handle(true)
					suppress_orbit = true
				elif event.pressed and event.double_click:
					if backspace_view: set_backspace_view()
					elif escapement_view: set_escapement_view()
					elif linkage_view: set_linkage_view()
					elif carriage_view: set_carriage_view(true)
					else: set_rear_view(rear_view)
				else: orbiting = event.pressed
				accept_event()
			MOUSE_BUTTON_MIDDLE:
				panning = event.pressed
				accept_event()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					var inward: bool = event.button_index == MOUSE_BUTTON_WHEEL_UP
					var desk := not (rear_view or linkage_view or carriage_view or escapement_view or backspace_view)
					if desk and (lens_zoom > 1. or (inward and distance <= 7.45)):
						var old := 1./lens_zoom
						var current := clampf(old*Lens.step(inward),2.2/(7.45*Lens.EXTRA),1.)
						if current > .999999: current = 1.
						lens_zoom = 1./current
						lens_offset = Lens.shift(lens_offset,event.position,size,old,current)
					else:
						distance = clampf(distance * Lens.step(inward),.28 if escapement_view else (7.45 if desk else 2.2),11.)
					_frame()
					accept_event()
	elif event is InputEventMouseMotion and not grabbed_key.is_empty():
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			_finish_key_grab(true)
		else:
			_drag_key(event.position)
		accept_event()
	elif event is InputEventMouseMotion and not handle_grab.is_empty():
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT)==0: _end_handle(true)
		elif handle_grab == MOUNTED_POSTCARD: _drag_postcard(event.position)
		else: _drag_handle(event.position)
		accept_event()
	elif event is InputEventMouseMotion and (orbiting or panning):
		orbiting = orbiting and bool(event.button_mask & MOUSE_BUTTON_MASK_RIGHT)
		panning = panning and bool(event.button_mask & MOUSE_BUTTON_MASK_MIDDLE)
		if panning or (orbiting and event.ctrl_pressed):
			var scale := 2.0 * distance * maxf(1.,1.28*size.y/maxf(1.,size.x)) / lens_zoom * tan(deg_to_rad(35.) * 0.5) / maxf(size.y, 1.0)
			camera_pan += scale * (-camera.global_basis.x * event.relative.x + camera.global_basis.y * event.relative.y)
		elif orbiting:
			yaw = wrapf(yaw - event.relative.x * 0.008, -PI, PI)
			elevation = clampf(elevation + event.relative.y * 0.007, -1.42, 1.42)
		_frame()
		accept_event()
	elif event is InputEventMouseMotion and (_can_bend_postcard() or (cover_depth >= .58 and ribbon_route.installed())):
		var label: String = _pick(event.position,true).get("label","")
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if label in [MOUNTED_POSTCARD,INSTALLED_RIBBON] else Control.CURSOR_ARROW


func _fit_starwheel_screw() -> void:
	# SM 8/9 plate 18, ref. 5. Fixed shoulder on the pinion side of the
	# spindle. Dimensions inferred from the existing mesh, in scene units.
	var wheel: Node3D = pivots[&"HildaEscapeWheel"]
	var mount := Node3D.new()
	mount.name = "HildaShoulderScrew"
	wheel.get_parent().add_child(mount)
	mount.transform = wheel.transform.translated_local(Vector3(0,0,-.080))
	escape_labels.parts[mount.name] = mount
	for slot in [false,true]:
		var face := MeshInstance3D.new()
		mount.add_child(face)
		var metal := StandardMaterial3D.new()
		metal.metallic = .72
		metal.roughness = .34
		if slot:
			var groove := BoxMesh.new()
			groove.size = Vector3(.061,.005,.0004)
			face.mesh = groove
			face.position.z = -.0091
			face.rotation.z = .56
			metal.albedo_color = Color("#252828")
		else:
			var head := CylinderMesh.new()
			head.top_radius = .032
			head.bottom_radius = .035
			head.height = .009
			face.mesh = head
			face.rotation.x = -PI/2.
			face.position.z = -.0045
			metal.albedo_color = Color("#bdc4c4")
		face.material_override = metal
		face.layers = 15
