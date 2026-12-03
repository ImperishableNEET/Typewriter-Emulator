extends RefCounted
## Layer six exposes the operating train in place, through the intact cabinet.

const MODE := 17
const LAYER := 6
const MASK := 1 << (LAYER - 1)
const PARTS := [
	"DriveMotor", "DriveBelt", "CycleShaft", "OperationalShaft", "OperationalBearing",
	"ClutchPulley", "ClutchLockout", "HandCycleWheel", "PowerSwitch",
	"PositiveBail", "NegativeBail",
	"TiltDifferential", "TiltBalanceBeam", "RotateDifferential", "TiltArm", "RotateArm",
	"FixedTiltPulley", "ShiftArm", "Rocker", "RibbonLift", "RibbonSpan",
	"ImpressionFollower", "ImpressionPrintCam", "PlatenFeed", "FeedRollRelease",
	"IndexPawl", "IndexRatchet", "ReturnKey", "SpaceKey", "IndexKey", "BackspaceKey", "CorrectionKey",
	"CycleCheckPawl", "CycleLatchBracket", "CycleLatchPawl", "CycleReleaseSpring",
	"ClutchLockoutGrip", "LockoutInterposer", "ExpressBellcrank", "BellHammer",
	"CorrectionInterposer", "CorrectionLatch", "CorrectionLift", "TapeFeedSwing",
	"TabRack", "TabKey", "TabRocker", "TabLever", "LineLock", "CopyControlLever",
]
const PREFIXES := ["SelectorBail", "Latch", "TiltSpan", "RotateSpan", "CycleClutch", "Return", "Escape"]
const LABELS := [
	["DriveMotor", "Motor & belt", Vector2(80, -54)],
	["CycleClutchLatch", "Cycle clutch", Vector2(35, 45)],
	["OverviewKeyPath", "Key & selector", Vector2(-110, 38)],
	["TypeElement", "Type element", Vector2(-55, -60)],
	["ReturnEscapementPawl", "Escapement", Vector2(-120, 20)],
	["IndexPawl", "Paper feed", Vector2(14, -45)],
	["BackspaceRatchet", "Rotary backspace", Vector2(36, 40)],
	["SpaceKey", "Spacebar", Vector2(28, 30)],
]

const CAPACITY := 3
const ANCHORS := "mwt"
var trains := preload("res://machines/serena/SerenaKeyTrains.gd").new()
var storage_hardware := preload("res://machines/serena/SerenaStorageHardware.gd").new()
var recent: Array[String] = []
var displayed: Array = []
var caps := {}
var captions := LABELS.duplicate(true)

func prepare(view, keyboard: Dictionary) -> void:
	var chassis: Node3D = view.parts.ChassisFrame
	for pattern in ["Carrier guide shaft*", "Inner side frame*", "Frame end bracket*", "Platen bearing carrier*",
			"Mechanism cross shaft*", "Print shaft", "Margin bell gong", "*carrier tape*", "*tape drive",
			"*tape return", "*tape pulley", "*cord clamp", "Follower fulcrum"]:
		for surface in chassis.find_children(pattern, "MeshInstance3D", true, false):
			surface.set_layer_mask_value(LAYER, true)
	trains.setup(view, keyboard)
	storage_hardware.setup(view, trains)
	for key in view.PRINT_KEY_ORDER:
		var cap: Node3D = view.parts.get("PrintKey_%02d" % view.PRINT_KEY_ORDER.find(key))
		if cap:
			var surfaces: Array = cap.find_children("*", "MeshInstance3D", true, false)
			if cap is MeshInstance3D:
				surfaces.push_front(cap)
			caps[key] = surfaces
			set_cap(key, ANCHORS.contains(key))
	displayed.assign(ANCHORS.split(""))
	view.parts["OverviewKeyPath"] = view.parts.SelectorInterposer
	for id in PARTS:
		view.include_in_inspection(view.parts.get(id), LAYER)
	for id: String in view.parts:
		for prefix in PREFIXES:
			if id.begins_with(prefix):
				view.include_in_inspection(view.parts[id], LAYER)
				break

func set_cap(key: String, shown: bool) -> void:
	for surface: MeshInstance3D in caps[key]:
		surface.set_layer_mask_value(LAYER, shown)

func record_cycle(event: Dictionary) -> void:
	var key := str(event.get("key", ""))
	if not caps.has(key):
		return
	recent.erase(key)
	recent.push_front(key)
	if recent.size() > CAPACITY:
		recent.pop_back()

func update(view, pose: Dictionary) -> void:
	var depths: Dictionary = pose.get("print_keys", {})
	var motion: Dictionary = pose.get("selector", {})
	var active := str(motion.get("key", ""))
	var storage: Dictionary = pose.get("storage", {})
	var queued := str(storage.get("queued", ""))
	var blocked: Array = storage.get("blocked", [])
	var shown: Array = []
	var label_key := ""
	if view.camera_mode == MODE:
		if caps.has(active):
			shown.append(active)
		if caps.has(queued) and not shown.has(queued):
			shown.append(queued)
		for key in blocked:
			if caps.has(key) and not shown.has(key):
				shown.append(key)
		if not pose.get("overview_replay", false):
			# A partial mouse/analog press previews the linkage without counting as typing.
			for key in depths:
				if caps.has(key) and depths[key] > 0 and not shown.has(key):
					shown.append(key)
			for key in (ANCHORS.split("") if recent.is_empty() else recent):
				if not shown.has(key):
					shown.append(key)
		shown.resize(mini(CAPACITY, shown.size()))
		if not shown.is_empty() and (not recent.is_empty() or not depths.is_empty() or caps.has(active)):
			label_key = shown[0]
	for key in displayed:
		if not shown.has(key):
			set_cap(key, false)
			trains.set_key_pose(key, false, 0.0, 0.0, 0.0)
	for key in shown:
		if not displayed.has(key):
			set_cap(key, true)
		var driving: bool = key == active
		var depth := float(depths.get(key, 0.0))
		trains.set_key_pose(key, true, maxf(depth, float(motion.get("key_lever", 0.0)) if driving else 0.0),
			float(motion.get("interposer_down", 0.0)) if driving else (1.0 if key == queued else 0.12 if key in blocked else 0.0),
			float(motion.get("interposer_forward", 0.0)) if driving else 0.0)
	displayed = shown
	storage_hardware.update(shown, storage)
	view.parts["OverviewKeyPath"] = view.parts.SelectorInterposer if label_key.is_empty() else view.parts["PrintKey_%02d" % view.PRINT_KEY_ORDER.find(label_key)]
	captions[2][1] = "Key & selector" if label_key.is_empty() else "%s key & selector" % ("¼/½" if label_key == "[" else label_key.to_upper())
	captions.resize(LABELS.size())
	captions[6] = LABELS[6]
	captions[7] = LABELS[7]
	match pose.get("operating_key", ""):
		"tab", "tab_set", "tab_clear":
			captions[6] = ["TabLeverPawl", "Tab lever pawl", Vector2(66,-46)]
			captions[7] = ["TabMountStud", "Carrier mounting stud", Vector2(-75,48)]
		"space":
			captions[6] = ["EscapeTrigger", "Escapement trigger", Vector2(36, 40)]
			captions[1] = ["SpaceBackspaceFollower", "Space cam follower", Vector2(42, -40)]
		"backspace", "correct":
			var correcting: bool = pose.operating_key == "correct"
			captions[7] = ["CorrectionKey" if correcting else "BackspaceKey",
				"Correct key" if correcting else "Backspace key", Vector2(28, 30)]
	if pose.get("space_stored", false):
		captions[1] = ["SpaceInterlockInterposer", "Space held by interlock", Vector2(42, -40)]
	elif pose.get("operating_key", "") != "space":
		captions[1] = LABELS[1]
	if float(pose.get("tape_lift", 0.0)) > 0.05:
		captions.append(["TapeLiftArm", "Correction tape lift", Vector2(42, -32)])
	elif float(pose.get("ribbon_lift", 0.0)) > 0.05:
		captions.append(["RibbonLiftArm", "Ribbon lift", Vector2(42, -32)])
	if float(pose.get("tilt_detent", 0.0)) >= 0.999:
		captions.append(["DetentTiltTip", "Element detent", Vector2(-80, 45)])
	if not queued.is_empty() and trains.trains.has(queued):
		view.parts["StoredKeyLatch"] = storage_hardware.springs[queued]
		captions.append(["StoredKeyLatch", "%s latched" % queued.to_upper(), Vector2(78, -12)])
	if not blocked.is_empty() and trains.trains.has(blocked.back()):
		var stopped: String = blocked.back()
		view.parts["BlockedKeyLug"] = trains.trains[stopped].interposer.get_node("CompensatorLugTip")
		captions.append(["BlockedKeyLug", "%s blocked" % stopped.to_upper(), Vector2(-105, -32)])
	view.clutch_labels.overview_captions = captions
