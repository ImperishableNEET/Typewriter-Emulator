extends RefCounted
## Bench service controls keep the rest of the machine registered while parts are parked.
const PARTS := {
	"cassette": {"label": "Ribbon cassette", "node": "RibbonCassette",
		"lift": Vector3(0, 4.8, 0), "park": Vector3(8, 7.0, 8.0)},
	"element": {"label": "Type element", "node": "TypeElement",
		"lift": Vector3(0, 3.6, 0), "park": Vector3(-5.5, 7.0, 3.0)},
	"supply": {"label": "Correction supply spool", "node": "CorrectionSupply",
		"lift": Vector3(0, 4.2, 0), "park": Vector3(-9.0, 5.8, 7.0)},
	"takeup": {"label": "Correction take-up spool", "node": "CorrectionTakeup",
		"lift": Vector3(0, 4.2, 0), "park": Vector3(12.0, 5.8, 5.0)},
	"platen": {"label": "Platen", "node": "PlatenFeed",
		"lift": Vector3(0, 5.2, 0), "park": Vector3(0, 8.0, -6.0)},
	"deflector": {"label": "Paper deflector", "node": "PaperDeflector",
		"lift": Vector3(0, 4, 0), "park": Vector3(0, 7, 11)},
	"front_roll": {"label": "Front feed roll", "node": "FeedRollFront",
		"lift": Vector3(0, 4, 0), "park": Vector3(-2, 9, 18)},
	"rear_roll": {"label": "Rear feed roll", "node": "FeedRollRear",
		"lift": Vector3(0, 4, 0), "park": Vector3(3, 10, 17)},
	"cardholder": {"label": "Correcting cardholder and bracket", "node": "CorrectingCardholder",
		"lift": Vector3(0, 3, 0), "park": Vector3(-16, 9, 10)},
	"tilt_tape": {"label": "Tilt selector tape", "node": "TiltTerminal",
		"lift": Vector3(0, 4, 0), "park": Vector3(-8, 5, 4)},
	"rotate_tape": {"label": "Rotate selector tape", "node": "RotateTerminal",
		"lift": Vector3(0, 4, 0), "park": Vector3(8, 5, 4)},
	"case": {"label": "Upper cabinet", "node": "CaseShell",
		"lift": Vector3(0, 10.0, 0), "park": Vector3(-50, 0, -33)},
	"grille": {"label": "Rear vent grille", "node": "VentGrille",
		"lift": Vector3(0, 10.5, 0), "park": Vector3(0, 10.5, 0)},
	"bottom": {"label": "Bottom pan", "node": "BottomPan",
		"lift": Vector3(0, -4.5, 0), "park": Vector3(0, -6.0, 1.0)},
}
const CABINET_CONTROLS := {
	"paper_table": ["Pivot paper table back", "Return paper table forward"],
	"case_left_release": ["Pull left cabinet release", "Seat left cabinet release"],
	"case_right_release": ["Pull right cabinet release", "Seat right cabinet release"],
	"margin_left_lift": ["Latch left margin lever up", "Lower left margin lever"],
	"margin_right_lift": ["Latch right margin lever up", "Lower right margin lever"],
	"pointer_lift": ["Latch red pointer up", "Lower red pointer"],
	"bottom_release": ["Pull bottom cover release", "Seat bottom cover release"],
	"chassis_tilt": ["Tilt chassis up", "Lower chassis into pan"],
}
const CASE_RELEASES := ["case_left_release", "case_right_release"]
const SCALE_LIFTS := ["margin_left_lift", "margin_right_lift", "pointer_lift"]
const SERVICE_ORDER := ["cover", "cassette", "element", "supply", "takeup", "paper_table",
	"platen", "deflector", "front_roll", "rear_roll", "cardholder", "case_left_release", "case_right_release", "margin_left_lift", "margin_right_lift",
	"pointer_lift", "case", "grille", "bottom_release", "chassis_tilt", "bottom", "tilt_tape", "rotate_spring", "rotate_tape"]

const THREAD_GUIDES := {
	"ribbon": ["Lead ribbon into the left guide", "Seat ribbon in the left lift finger",
		"Draw ribbon across the print opening", "Seat ribbon in the right guide", "Take up slack at the cassette"],
	"tape": ["Lead tape from the supply spool into the guide", "Pass tape behind the left guide",
		"Pass tape behind the separator wire", "Pass tape behind the right guide and feed roller",
		"Wind the seated take-up spool until the leader feeds past the roller"],
}

var cover_open := true
var cover_position := 1.0
var away := {}
var amount := {}
var load_mode := ""
var lever_progress := {"ribbon": 0.0, "tape": 0.0}
var threaded := {"ribbon": 5, "tape": 5}
var platen_latches := {"platen_left_latch": false, "platen_right_latch": false}

const MEDIA_PARTS := ["cassette","supply","takeup"]

func media_state() -> Dictionary:
	var removed := []
	for id in MEDIA_PARTS:
		if away.has(id): removed.append(id)
	return {"cover_open":cover_open,"load_mode":load_mode,"removed":removed,"threaded":threaded.duplicate()}

static func valid_media_state(value: Variant) -> bool:
	if not value is Dictionary: return false
	if value.is_empty(): return true
	if not value.get("cover_open") is bool or value.get("load_mode") not in ["","ribbon","tape"]: return false
	if not value.get("removed") is Array or value.removed.size()>MEDIA_PARTS.size(): return false
	if not value.get("threaded") is Dictionary: return false
	for id in value.removed:
		if id not in MEDIA_PARTS or value.removed.count(id)!=1: return false
	for kind in THREAD_GUIDES:
		var n = value.threaded.get(kind)
		if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(n) or n!=floorf(n) or n<0. or n>5.: return false
		if kind!=value.load_mode and n!=5: return false
	if not value.cover_open and (not value.load_mode.is_empty() or not value.removed.is_empty()): return false
	if value.load_mode=="ribbon":
		if "takeup" in value.removed or "supply" in value.removed: return false
		if "cassette" in value.removed and value.threaded.ribbon!=0: return false
	if value.load_mode=="tape":
		if "cassette" in value.removed: return false
		if "supply" in value.removed and value.threaded.tape!=0: return false
		if "takeup" in value.removed and value.threaded.tape>4: return false
	return true

func restore_media_state(value: Dictionary):
	cover_open = value.get("cover_open",true)
	cover_position = float(cover_open)
	load_mode = value.get("load_mode","")
	for kind in THREAD_GUIDES:
		threaded[kind] = int(value.get("threaded",{}).get(kind,5))
		lever_progress[kind] = float(load_mode == kind)
	for id in MEDIA_PARTS:
		if id in value.get("removed",[]): away[id] = true
		else: away.erase(id)
		amount[id] = float(away.has(id))

func is_busy() -> bool:
	if not is_equal_approx(cover_position, float(cover_open)):
		return true
	for id in SERVICE_ORDER:
		if id == "cover":
			continue
		if not is_equal_approx(float(amount.get(id, 0.0)), float(away.has(id))):
			return true
	for medium in THREAD_GUIDES:
		if not is_equal_approx(float(lever_progress[medium]), float(load_mode == medium)):
			return true
	return false

func obstruction(id: String, remove: bool, machine, by_hand := false) -> String:
	if id == "cover":
		if is_busy() or machine.has_pending_motion():
			return "Wait for the moving assembly to settle"
		return "Return the load lever to type and refit parked assemblies before closing the cover" if not remove and (not away.is_empty() or not load_mode.is_empty()) else ""
	if machine.powered or machine.has_pending_motion():
		return "Switch off the motor and let the drive stop"
	if is_busy():
		return "Wait for the moving assembly to settle"
	if not load_mode.is_empty():
		var permitted := ["cassette"] if load_mode == "ribbon" else ["supply", "takeup"]
		if id not in permitted:
			return "Return the load lever to type before servicing other assemblies"
	if id != "bottom" and not cover_open:
		return "Open the cover for access"
	if id == "element" and (machine.shift_locked or not is_zero_approx(machine.shift_position)):
		return "Power on, return to lowercase, then switch off for element service"
	if id == "cassette" and not remove and (away.has("supply") or away.has("takeup")):
		return "Refit both correction spools before the cassette"
	if id in ["supply", "takeup"] and not away.has("cassette") and load_mode != "tape":
		return "Lift the ribbon cassette to expose the correction spools"
	if load_mode == "tape" and id == "takeup" and remove and not away.has("supply"):
		return "Lift the supply spool first"
	if load_mode == "tape" and id == "takeup" and not remove and threaded.tape < 4:
		return "Seat the supply spool and thread through the guides first"
	if id == "platen" and (machine.paper_loaded or not machine.bail_open or not machine.paper_released):
		return "Remove the sheet, open the bail and release the feed rollers"
	if id == "platen" and by_hand and platen_latches.values().has(false):
		return "Release both platen latches before moving the platen"
	if id in ["deflector", "front_roll", "rear_roll", "cardholder"] and not away.has("platen"):
		return "Lift the platen to expose the paper feed"
	if id == "platen" and not remove and away.has("deflector"):
		return "Refit the paper deflector before seating the platen"
	if id in ["front_roll", "rear_roll"]:
		if not away.has("deflector"):
			return "Lift the paper deflector to expose the feed rolls"
		if not remove and away.has("cardholder"):
			return "Refit the correcting cardholder and bracket before the feed rolls"
	if id == "deflector" and not remove and (away.has("front_roll") or away.has("rear_roll")):
		return "Refit both feed rolls before the paper deflector"
	if id == "cardholder" and (not away.has("front_roll") or not away.has("rear_roll")):
		return "Lift both feed rolls before moving the correcting cardholder and bracket"
	if id in ["tilt_tape", "rotate_spring", "rotate_tape"] and not away.has("cardholder"):
		return "Remove the correcting cardholder and bracket to reach the selector tapes"
	if id == "cardholder" and not remove and away.has("tilt_tape"):
		return "Refit both selector tapes before seating the cardholder"
	if id == "rotate_spring" and not away.has("tilt_tape"):
		return "Unhook and remove the tilt tape first"
	if id == "rotate_spring" and away.has("rotate_tape"):
		return "Seat the rotate tape before restoring its working tension"
	if id == "rotate_tape" and not away.has("rotate_spring"):
		return "Control the rotate spring and release its tension first"
	if id == "tilt_tape" and not remove and away.has("rotate_spring"):
		return "Restore rotate tape tension before seating the tilt tape above it"
	return cabinet_obstruction(id, remove, machine)

func cabinet_obstruction(id: String, remove: bool, machine) -> String:
	if id == "bottom" and cabinet_active():
		return "Restore the cabinet service controls before pulling the inspection pan"
	if id == "paper_table":
		if remove:
			if away.has("bottom"):
				return "Reseat the inspection pan before starting cabinet service"
			if abs(machine.position) > 120:
				return "Center the carrier before pivoting the paper table"
			if machine.position - machine.left_margin < 120 or machine.right_margin - machine.position < 120:
				return "Move both margin stops clear of the carrier"
			if machine.paper_loaded or not machine.bail_open or not machine.paper_released:
				return "Remove the sheet, open the bail and release the feed rollers"
		elif away.has("platen") or platen_latches.values().has(true):
			return "Refit the platen and secure both latches before returning the paper table"
	if id == "platen":
		if not away.has("paper_table"):
			return "Pivot the paper table back before moving the platen"
		if away.has("bottom_release"):
			return "Lower the chassis and seat the bottom release before removing the platen"
		if not remove and away.has("case") and not away.has("grille"):
			return "Lift the vent grille before reinstalling the platen"
		if not remove and not away.has("case") and (away.has(CASE_RELEASES[0]) or away.has(CASE_RELEASES[1])):
			return "Seat both cabinet releases before refitting the platen"
	if id in CASE_RELEASES:
		if not away.has("platen"):
			return "Lift the platen before pulling the cabinet releases"
		if not remove:
			for lift in SCALE_LIFTS:
				if away.has(lift):
					return "Lower both margin levers and the red pointer before seating the releases"
	if id in SCALE_LIFTS:
		if not away.has(CASE_RELEASES[0]) or not away.has(CASE_RELEASES[1]):
			return "Pull both cabinet releases before raising the margin levers and pointer"
		if not remove and away.has("case"):
			return "Refit the upper cabinet before lowering the margin levers and pointer"
	if id == "case":
		if not away.has("platen"):
			return "Lift the platen before moving the upper cabinet"
		for lift in SCALE_LIFTS:
			if not away.has(lift):
				return "Raise both margin levers and the red pointer before lifting the cabinet"
		if not remove and away.has("grille"):
			return "Refit the rear vent grille before lowering the upper cabinet"
	if id == "grille":
		if not away.has("case") or not away.has("platen"):
			return "Lift the upper cabinet and platen before moving the vent grille"
	if id == "bottom_release":
		if remove and (not away.has("grille") or away.has("platen") or platen_latches.values().has(true)):
			return "Lift the grille, reseat the platen and lock both platen latches"
		if not remove and away.has("chassis_tilt"):
			return "Lower the chassis fully into its pan before seating the bottom release"
	if id == "chassis_tilt" and not away.has("bottom_release"):
		return "Pull the bottom cover release before tilting the chassis"
	return ""

func cabinet_active() -> bool:
	return away.has("paper_table")

func action_label(id: String) -> String:
	if id == "rotate_spring":
		return "Restore rotate spring tension" if away.has(id) else "Release rotate spring tension"
	if id == "cover":
		return "Close cover" if cover_open else "Open cover"
	if CABINET_CONTROLS.has(id):
		return CABINET_CONTROLS[id][int(away.has(id))]
	return "%s %s" % ["Refit" if away.has(id) else "Lift", PARTS[id].label]

func request(id: String, machine, by_hand := false) -> String:
	var remove := not cover_open if id == "cover" else not away.has(id)
	var reason := obstruction(id, remove, machine, by_hand)
	if not reason.is_empty():
		return reason
	if id == "cover":
		cover_open = remove
	elif remove:
		away[id] = true
		if not load_mode.is_empty():
			threaded[load_mode] = 0
	else:
		away.erase(id)
	if id == "platen" and not by_hand:
		for latch in platen_latches:
			platen_latches[latch] = remove
	return ""

func set_platen_latch(id: String, released: bool, machine) -> String:
	if not platen_latches.has(id):
		return "Unknown platen latch"
	if away.has("bottom_release"):
		return "Seat the bottom release before operating the platen latches"
	if platen_latches[id] == released:
		return ""
	var reason := obstruction("platen", true, machine)
	if not reason.is_empty():
		return reason
	if not released and away.has("platen"):
		return "Reseat the platen before locking its latches"
	platen_latches[id] = released
	return ""

func load_request(medium: String, machine) -> String:
	if machine.powered or machine.has_pending_motion():
		return "Switch off the motor and let the drive stop"
	if is_busy():
		return "Wait for the lever or assembly to settle"
	if load_mode == medium:
		if not away.is_empty() or threaded[medium] < THREAD_GUIDES[medium].size():
			return "Seat the consumable and finish threading it before returning to type"
		load_mode = ""
	elif not load_mode.is_empty():
		return "The load levers interlock. Return the other lever to type first"
	elif not cover_open:
		return "Open the cover for access"
	elif not away.is_empty():
		return "Refit the parked assemblies before loading ribbon or tape"
	elif abs(machine.position) > 120:
		return "Center the carrier before loading"
	elif medium == "ribbon" and machine.bail_open:
		return "Close the bail before loading the ribbon"
	else:
		load_mode = medium
	return ""

func thread_next() -> String:
	if load_mode.is_empty():
		return "Move a load lever to its load position"
	if is_busy():
		return "Wait for the assembly to settle"
	if load_mode == "ribbon" and away.has("cassette"):
		return "Seat the cassette before threading"
	if load_mode == "tape":
		if away.has("supply"):
			return "Seat the supply spool before threading"
		if threaded.tape >= 4 and away.has("takeup"):
			return "Seat the take-up spool before taking up slack"
	if threaded[load_mode] < THREAD_GUIDES[load_mode].size():
		threaded[load_mode] += 1
	return ""

func threading_hint() -> String:
	if load_mode.is_empty():
		return "Choose a load lever to inspect its guides."
	var guides: Array = THREAD_GUIDES[load_mode]
	var step := int(threaded[load_mode])
	if load_mode == "tape" and step == 4 and away.has("takeup"):
		return "Seat the take-up spool on the right."
	return guides[step] if step < guides.size() else "Path threaded. Return the load lever to type when done."

func advance(delta: float):
	cover_position = move_toward(cover_position, float(cover_open), delta * 3.0)
	for id in SERVICE_ORDER:
		if id == "cover":
			continue
		amount[id] = move_toward(float(amount.get(id, 0.0)), float(away.has(id)), delta * 2.2)
	for medium in THREAD_GUIDES:
		lever_progress[medium] = move_toward(float(lever_progress[medium]), float(load_mode == medium), delta * 4.0)

func offset(id: String, stage: float = -1.0) -> Vector3:
	if stage < 0.0:
		stage = float(amount.get(id, 0.0))
	var part: Dictionary = PARTS[id]
	if id == "case":
		var parked: Vector3 = part.park
		var rise := smoothstep(0.0, 0.32, stage) - smoothstep(0.72, 1.0, stage)
		return Vector3.UP * part.lift.y * rise + parked * smoothstep(0.32, 0.72, stage)
	var release := 0.1 if id in ["platen", "element"] else 0.0
	return lerp(Vector3.ZERO, part.lift, smoothstep(release, 0.45, stage)) + (
		part.park - part.lift) * smoothstep(0.45, 1.0, stage)
