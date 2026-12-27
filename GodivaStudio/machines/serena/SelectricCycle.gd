extends RefCounted
## Phase advances in physical time. Replay reads the resulting record without firing events.
signal contacted(cycle: Dictionary)
signal escaped(cycle: Dictionary)
signal backspaced(cycle: Dictionary)
signal indexed(cycle: Dictionary)
signal tabbed(cycle: Dictionary)
signal bell_rang(cycle: Dictionary)
signal changed
signal cycle_started(cycle: Dictionary)
signal cycle_finished(cycle: Dictionary)
signal phase_advanced(cycle: Dictionary, previous: float, next: float)
signal shift_engaged
signal space_stored_input

const UNITS_PER_INCH := 120
# 130 pica or 156 elite intervals on Serena’s photographed 13-inch scale.
const MIN_POSITION := -780
const MAX_POSITION := 780
const DEFAULT_LEFT := -600
const DEFAULT_RIGHT := 600
const TIMING_PATH := "res://machines/serena/selection.json"
const Selector := preload("res://machines/serena/SerenaSelector.gd")
const MediaInventory := preload("res://machines/serena/SerenaMediaInventory.gd")
const CORRECT_KEY := "correct"
const BACKSPACE_KEY := "backspace"
const INDEX_KEY := "index"
const RETURN_KEY := "return"
const SPACE_KEY := "space"
const TAB_KEY := "tab"
const TAB_SET_KEY := "tab_set"
const TAB_CLEAR_KEY := "tab_clear"
const MARGIN_RELEASE_KEY := "margin_release"
const EXP_KEY := "exp"
const CARRIER_RETURN_SPEED := 3600.0
# IBM rotary-backspace universal rack, figure 7. Blade addresses use the
# twelve-pitch index. Physical offsets within each half inch are fitted.
const TAB_OFFSETS := [0, 11, 22, 27, 38, 49]
const TAB_TEN_TEETH := [0, 12, 24, 24, 36, 48]
const TAB_PAWL_DROP := 0.020 * UNITS_PER_INCH
const TAB_SPEED := 4200.0
const BELL_SPACES := 11
const Ink := preload("res://machines/serena/SerenaInk.gd")
const MAX_LINE := 47
const MAX_PAPER_OFFSET := 3.0
const MAX_PAPER_SKEW := PI / 60.0
const MAX_PAPER_GRIP_SHIFT := 3.0
const BAIL_LIMIT := 17.9
const BAIL_SEPARATION := 2.2
const LINES_PER_PLATEN_TOOTH := 0.5
const FEED_START := 0.19
const FEED_END := 0.70
# Rotary backspace shares the single-sided operational cam with Return and Index.
# Phase landmarks approximate the driver and ratchet order in IBM PDF pp. 121–124.
const BACKSPACE_CAM_DEGREES := 360.0
const BACKSPACE_ARM := 0.16
const BACKSPACE_START := 0.24
const BACKSPACE_DRIVE_10 := 0.32
const BACKSPACE_DRIVE_12 := 0.38
const BACKSPACE_END := 0.67
# IBM service manual PDF pp. 91, 99–101. The half-turn cam powers Space,
# while the filter-shaft interlock stores the interposer through a print cycle.
const SPACE_CAM_DEGREES := 180.0
const SPACE_ESCAPE := 0.48
const SPACE_ESCAPE_END := 0.69
# Phase landmarks approximate the cam order in IBM's service manual, PDF pp. 202–216.
const RIBBON_FEED_START := 0.78
const RIBBON_FEED_END := 0.98
const TAPE_LIFT_START := 0.23
const TAPE_LIFT_PEAK := 0.53
const TAPE_LIFT_FALL := 0.70
const TAPE_LIFT_REST := 0.92
const TAPE_TAKEUP_START := 0.27
const TAPE_TAKEUP_END := 0.49
const TAPE_WIND_START := 0.75
const TAPE_WIND_END := 0.96

var specification: Dictionary
var powered := false
var shift_requested := false
var shift_position := 0.0
var shift_locked := false
var shift_motion := 0
var impression_setting := 3
var pitch := 12
var half_backspace := 0.0
var position := DEFAULT_LEFT
var line := 0.0
var line_spacing := 1.0
var platen_turn := 0.0
var ratchet_turn := 0.0
var platen_detent_released := false
var platen_variable := false
var paper_loaded := true
var paper_released := false
var bail_open := false
var bail_left_x := -14.1
var bail_right_x := 11.6
var paper_offset := 0.0
var paper_skew := 0.0
var paper_flex_state: Dictionary = {}
var postcard := false
# Maps the strike carrier position to effective sheet movement in cm,
# positive right and up. Sample each stroke even when one tick runs several.
var medium_at_contact: Callable
var paper_grip_at_contact: Callable
var paper_edge_guide := 0.0
var copy_setting := 0
var phase := 1.0
var active: Dictionary
var queued_key := ""
var space_stored := false
var blocked_keys: Dictionary[String, String] = {}
# Independent shadow histories allow comparison after a stroke without
# replaying keystrokes into the live machine. Absolute angle in teeth.
var spring_heads := [0.,0.,0.,0.,0.,0.]
var last: Dictionary
var impressions: Array[Dictionary] = []
var print_count := 0
var media_inventory := MediaInventory.new()
var operational_angle := 0.0
var belt_travel := 0.0
var motor := preload("res://machines/serena/SerenaMotor.gd").new()
var hand_lockout_held := false
var message := ""
var correction_armed := false
var correction_feed := 0
var left_margin := DEFAULT_LEFT
var right_margin := DEFAULT_RIGHT
var tab_stops: Array[int] = []
var margin_released := false
var keyboard_locked := false
var express := false
var tab_clear_held := false

func _init():
	if FileAccess.file_exists(TIMING_PATH):
		var data = JSON.parse_string(FileAccess.get_file_as_string(TIMING_PATH))
		if data is Dictionary:
			specification = data

func set_power(on: bool):
	if on and active.get("hand_driven", false):
		return
	hand_lockout_held = false
	powered = on
	if not on:
		queued_key = ""
		space_stored = false
		release_exp()
	record_storage()
	message = "Motor running" if on else "Motor off"
	changed.emit()

func set_shift(down: bool):
	if shift_requested == down:
		return
	shift_requested = down
	if not active.is_empty():
		message = "Shift requested during active cycle"
	changed.emit()

func paper_controls_ready() -> bool:
	if has_pending_motion():
		return paper_control_message("Wait for the current key cycle to finish", false)
	return true

func has_pending_motion() -> bool:
	return not active.is_empty() or not queued_key.is_empty() or space_stored

func paper_control_message(feedback: String, accepted: bool = true) -> bool:
	message = feedback
	changed.emit()
	return accepted

func set_impression_setting(setting: int) -> bool:
	if setting < 1 or setting > 5 or not paper_controls_ready():
		return false
	impression_setting = setting
	return paper_control_message("Impression control %d" % setting)

func set_line_spacing(spacing: float) -> bool:
	if spacing not in [1.0, 1.5, 2.0] or not paper_controls_ready():
		return false
	line_spacing = spacing
	return paper_control_message("Line spacing ×%s" % str(spacing))

func set_platen_detent_released(released: bool) -> bool:
	if not paper_controls_ready():
		return false
	if not released:
		var seated := snappedf(ratchet_turn, LINES_PER_PLATEN_TOOTH)
		var travel := seated - ratchet_turn
		if not platen_variable and not paper_travel_fits(travel):
			return paper_control_message("Turn the platen away from the sheet edge before engaging the detent", false)
		ratchet_turn = seated
		if not platen_variable:
			move_platen(travel)
	platen_detent_released = released
	return paper_control_message("Platen detent released" if released else "Platen detent engaged")

func set_platen_variable(enabled: bool) -> bool:
	if not paper_controls_ready():
		return false
	platen_variable = enabled
	return paper_control_message("Platen knob depressed" if enabled else "Platen knob released")

func set_paper_released(released: bool) -> bool:
	if not paper_controls_ready():
		return false
	paper_released = released
	return paper_control_message("Paper feed rollers released" if released else "Paper feed rollers engaged")

func set_bail_open(open: bool) -> bool:
	if not paper_controls_ready():
		return false
	bail_open = open
	return paper_control_message("Paper bail open" if open else "Paper bail closed")

func turn_platen(teeth: float) -> bool:
	if not is_finite(teeth) or not paper_controls_ready():
		return false
	var travel := teeth if platen_detent_released or platen_variable else roundf(teeth)
	travel *= LINES_PER_PLATEN_TOOTH
	if not paper_travel_fits(travel):
		return paper_control_message("End of diagnostic sheet", false)
	if not platen_variable:
		ratchet_turn += travel
	move_platen(travel)
	return paper_control_message("Platen turned")

func move_platen(travel: float):
	platen_turn += travel
	if paper_loaded and not paper_released:
		line += travel

func paper_travel_fits(travel: float) -> bool:
	return not paper_loaded or paper_released or (line + travel >= 0.0 and line + travel <= MAX_LINE)

func slide_released_sheet(travel: float) -> bool:
	return move_released_sheet(0.0, travel)

func move_bail_roller(side: String, x: float) -> bool:
	if not is_finite(x) or not paper_controls_ready():
		return false
	match side:
		"left":
			bail_left_x = bail_roller_target(side, x)
		"right":
			bail_right_x = bail_roller_target(side, x)
		_:
			return false
	return paper_control_message("Bail roller repositioned")

func bail_roller_target(side: String, x: float) -> float:
	if side == "left":
		return clampf(x, -BAIL_LIMIT, bail_right_x - BAIL_SEPARATION)
	return clampf(x, bail_left_x + BAIL_SEPARATION, BAIL_LIMIT)

func move_released_sheet(delta_x_cm: float, delta_lines: float, delta_skew_radians := 0.0) -> bool:
	if not is_finite(delta_x_cm) or not is_finite(delta_lines) or not is_finite(delta_skew_radians) or not paper_controls_ready():
		return false
	if not paper_loaded or not paper_released:
		return paper_control_message("Release the feed rollers to slide the sheet", false)
	var target := line + delta_lines
	if target < 0.0 or target > MAX_LINE:
		return paper_control_message("End of diagnostic sheet", false)
	line = target
	paper_offset = clampf(paper_offset + delta_x_cm, -MAX_PAPER_OFFSET, MAX_PAPER_OFFSET)
	paper_skew = clampf(paper_skew + delta_skew_radians, -MAX_PAPER_SKEW, MAX_PAPER_SKEW)
	return paper_control_message("Sheet repositioned")

func set_copy_setting(detent: int) -> bool:
	if detent < 0 or detent > 4 or not paper_controls_ready():
		return false
	copy_setting = detent
	return paper_control_message("Multiple copy control %s" % "ABCDE"[detent])

func set_paper_edge_guide(offset: float) -> bool:
	if not is_finite(offset) or not paper_controls_ready():
		return false
	paper_edge_guide = clampf(offset, -MAX_PAPER_OFFSET, MAX_PAPER_OFFSET)
	return paper_control_message("Paper edge guide set")

func load_sheet(fresh: bool = false, preserve_registration := false, guided := false, fresh_postcard := false) -> bool:
	if not paper_controls_ready():
		return false
	if paper_loaded:
		return paper_control_message("Remove the current sheet first", false)
	if not bail_open:
		return paper_control_message("Open the bail to insert a sheet", false)
	if fresh:
		postcard = fresh_postcard
		impressions.clear()
		paper_flex_state = {}
	paper_loaded = true
	if fresh or not preserve_registration:
		line = 0.0
		paper_skew = 0.0
	if fresh or not preserve_registration or guided:
		paper_offset = paper_edge_guide
	last.clear()
	return paper_control_message("Blank sheet inserted" if fresh else "Sheet reinserted")

func remove_sheet() -> bool:
	if not paper_controls_ready():
		return false
	if not paper_loaded:
		return paper_control_message("There is no sheet to remove", false)
	if not bail_open or not paper_released:
		return paper_control_message("Open the bail and release the paper feed rollers", false)
	paper_loaded = false
	last.clear()
	return paper_control_message("Sheet removed")

func replace_medium(medium: String) -> bool:
	if medium not in MediaInventory.MEDIA or has_pending_motion():
		return false
	media_inventory.replace(medium)
	last.clear()
	changed.emit()
	return true

func strike(key: String) -> bool:
	return engage_key(key, not powered and hand_lockout_held)

func hand_cycle_key(key: String) -> bool:
	return key in [BACKSPACE_KEY, CORRECT_KEY] or specification.get("keys", {}).has(key)

func release_blocked_key(key: String):
	if blocked_keys.erase(key):
		record_storage()
		changed.emit()

func reject_key(key: String, print_cycle: bool, reason: String) -> bool:
	if print_cycle:
		blocked_keys[key] = reason
		record_storage()
	return paper_control_message(reason, false)

func record_storage():
	if active.is_empty():
		return
	var transitions: Array = active.storage_changes
	var snapshot := {"phase": phase, "queued": stored_character(), "blocked": blocked_keys.duplicate(),
		"space_stored": space_stored}
	# Scrubbing samples each angle after all input recorded at that angle.
	if not transitions.is_empty() and transitions.back().phase == phase:
		transitions[-1] = snapshot
	else:
		transitions.append(snapshot)

func stored_character() -> String:
	return queued_key if specification.get("keys", {}).has(queued_key) else ""

func storage_pose(cycle: Dictionary, at: float) -> Dictionary:
	var queued := stored_character()
	var blocked := blocked_keys
	var stored_space := space_stored
	if not cycle.is_empty() and cycle != active:
		queued = ""
		blocked = {}
		stored_space = false
		for transition in cycle.get("storage_changes", []):
			if float(transition.phase) > at:
				break
			queued = transition.queued
			blocked = transition.blocked
			stored_space = transition.get("space_stored", false)
	var is_print: bool = not cycle.get("face", {}).is_empty()
	var filter_open := is_print and at >= timing("storage_open")
	var occupant: String = cycle.key if is_print and not filter_open else queued
	var shaft := 180.0 * (float(cycle.get("print_count", print_count)) + (at if is_print else 0.0))
	return {"occupant": occupant, "queued": queued, "blocked": blocked.keys(),
		"reason": blocked.values().back() if not blocked.is_empty() else "",
		"shaft": shaft, "filter_open": filter_open, "space_stored": stored_space and at < 1.0}

func engage_key(key: String, hand: bool, releasing_space := false) -> bool:
	var backspace_cycle := key == BACKSPACE_KEY or key == CORRECT_KEY
	var feed_cycle := key == INDEX_KEY or key == RETURN_KEY
	var print_cycle: bool = specification.get("keys", {}).has(key)
	var manual_cycle := key == TAB_SET_KEY or key == TAB_CLEAR_KEY or key == MARGIN_RELEASE_KEY
	if specification.is_empty():
		return false
	if not powered and not manual_cycle and not (hand and hand_cycle_key(key)):
		return reject_key(key, true, "Keyboard interlock · power lockout engaged") if print_cycle else false
	if not print_cycle and not backspace_cycle and not feed_cycle and not manual_cycle and key not in [SPACE_KEY, TAB_KEY, EXP_KEY]:
		return false
	if (key == RETURN_KEY and active.get("key") == TAB_KEY) or (key == TAB_KEY and active.get("key") == RETURN_KEY):
		if key == RETURN_KEY and not platen_variable and not paper_travel_fits(line_spacing):
			return false
		interrupt_travel()
	if print_cycle and keyboard_locked:
		return reject_key(key, true, "Right margin locked")
	if key == SPACE_KEY and not active.get("face", {}).is_empty():
		if space_stored:
			return paper_control_message("Spacebar interposer already stored", false)
		space_stored = true
		record_storage()
		space_stored_input.emit()
		return paper_control_message("Spacebar stored until the print cycle finishes")
	if not releasing_space and (not active.is_empty() or not queued_key.is_empty() or (not hand and not manual_cycle and not shift_settled())):
		if not active.is_empty() and (active.get("key") == EXP_KEY or phase < timing("storage_open")):
			return reject_key(key, print_cycle, "Keyboard interlock · compensator occupied")
		if not queued_key.is_empty():
			return reject_key(key, print_cycle, "Keyboard interlock · another key is waiting")
		blocked_keys.erase(key)
		queued_key = key
		record_storage()
		message = "Key waiting at the interlock"
		changed.emit()
		return true
	var step := column_step()
	var correcting := correction_armed and print_cycle
	var destination := position
	var next_line := line
	var next_platen_turn := platen_turn
	var next_ratchet_turn := ratchet_turn
	if print_cycle:
		if position >= MAX_POSITION and not correcting:
			return reject_key(key, true, "End of carrier track")
		if not correcting:
			var right_stop := MAX_POSITION if margin_released and position >= right_margin else right_margin
			destination = mini(right_stop, position + step)
	if key == SPACE_KEY and not correction_armed:
		destination = mini(MAX_POSITION, position + step)
	if backspace_cycle:
		destination = maxi(left_travel_limit(), position - step)
	if key == EXP_KEY:
		destination = left_travel_limit()
	if key == TAB_KEY:
		destination = tab_destination()
	if feed_cycle:
		if not platen_variable and not paper_travel_fits(line_spacing):
			message = "End of diagnostic sheet"
			changed.emit()
			return false
		next_ratchet_turn += line_spacing
		if not platen_variable:
			next_platen_turn += line_spacing
			if paper_loaded and not paper_released:
				next_line += line_spacing
		if key == RETURN_KEY:
			destination = left_travel_limit()
	var address: Dictionary = {}
	var selector_code: Dictionary = {}
	if print_cycle:
		var addresses: Array = specification.keys[key]
		address = addresses[int(shift_position)].duplicate()
		selector_code = Selector.encode(int(address.tilt), int(address.rotate))
	blocked_keys.erase(key)
	active = {
		"spring_start":spring_heads.duplicate(),
		"key": key, "shift": int(shift_position), "face": address, "selector_code": selector_code,
		"from_space_storage": releasing_space,
		"hand_driven": hand and hand_cycle_key(key), "drive_start": operational_angle,
		"belt_start": belt_travel, "power_at_release": powered, "rotor_start": motor.angle, "pawl_start": motor.pawl,
		"shift_locked": shift_locked,
		"origin": position, "destination": destination, "pitch": pitch,
		"impression_setting": impression_setting, "impression_count": impressions.size(), "print_count": print_count,
		"copy_setting": copy_setting, "paper_edge_guide": paper_edge_guide,
		"paper_offset": paper_offset, "paper_skew": paper_skew, "bail_left_x": bail_left_x, "bail_right_x": bail_right_x,
		"paper_loaded": paper_loaded, "paper_contact": false, "postcard": postcard, "paper_release": paper_released, "paper_bail": bail_open,
		"platen_detent_release": platen_detent_released, "platen_variable": platen_variable, "line_spacing": line_spacing,
		"platen_turn": platen_turn, "next_platen_turn": next_platen_turn,
		"ratchet_turn": ratchet_turn, "next_ratchet_turn": next_ratchet_turn,
		"correction_feed": correction_feed, "correcting": correcting,
		"ribbon_material_step": media_inventory.material_step("ribbon"),
		"tape_material_step": media_inventory.material_step("tape"),
		"ribbon_material_limit": media_inventory.material_limit("ribbon"),
		"tape_material_limit": media_inventory.material_limit("tape"),
		"correction_armed_before": correction_armed, "backspace": backspace_cycle,
		"feed": feed_cycle, "line": line, "next_line": next_line,
		"left_margin": left_margin, "right_margin": right_margin,
		"tab_stops_before": tab_stops.duplicate(), "tab_clear_before": tab_clear_held,
		"margin_released_before": margin_released, "keyboard_locked_before": keyboard_locked,
		"bell_at": bell_position(), "bell_phase": -1.0, "travel_fraction": 1.0,
		"cleared_stops": [], "clear_transitions": [],
		"storage_changes": [],
	}
	if key == TAB_KEY:
		var blade := next_tab_blade()
		active.tab_blade = blade
		active.tab_contact = maxf(position, tab_blade_x(blade) - 8.0)
	phase = 0.0
	record_storage()
	message = ""
	cycle_started.emit(active)
	changed.emit()
	return true

func shift_settled() -> bool:
	return is_equal_approx(shift_position, float(shift_requested))

func column_step() -> int:
	return 12 if pitch == 10 else 10

func set_margin(side: String, target: int = MAX_POSITION + 1) -> bool:
	if has_pending_motion() or side not in ["left", "right"]:
		return false
	if target == MAX_POSITION + 1:
		target = position
	var snapped := margin_target(side, target)
	if side == "left":
		left_margin = snapped
	else:
		right_margin = snapped
	margin_released = false
	keyboard_locked = is_locked_at(position, right_margin, margin_released)
	changed.emit()
	return true

func margin_target(side: String, target: int) -> int:
	var step := column_step()
	target = clampi(MIN_POSITION + roundi(float(target - MIN_POSITION) / step) * step, MIN_POSITION, MAX_POSITION)
	if side == "left":
		var last_tooth := MIN_POSITION + floori(float(mini(position, right_margin - step) - MIN_POSITION) / step) * step
		return mini(target, maxi(MIN_POSITION, last_tooth))
	return mini(MAX_POSITION, maxi(target, left_margin + step))

func bell_position() -> int:
	return right_margin - BELL_SPACES * column_step()

func left_travel_limit() -> int:
	if position < left_margin or (position == left_margin and margin_released):
		return MIN_POSITION
	return left_margin

func tab_destination() -> int:
	return tab_tooth(next_tab_blade(), column_step())

func next_tab_blade() -> int:
	var step := column_step()
	for stop in tab_stops:
		if tab_tooth(stop, step) > position + step:
			return stop
	return MAX_POSITION

static func tab_blade_x(stop: int) -> float:
	var group := floori(stop / 60.0) * 60
	return group + int(TAB_OFFSETS[posmod(stop, 60) / 10])

static func tab_tooth(stop: int, step: int) -> int:
	if step == 10:
		return stop
	var group := floori(stop / 60.0) * 60
	return group + int(TAB_TEN_TEETH[posmod(stop, 60) / 10])

func set_tab_at(stops: Array, target: int, step: int):
	var tooth := MIN_POSITION + roundi(float(target - MIN_POSITION) / step) * step
	for blade in range(maxi(MIN_POSITION, tooth - 10), mini(MAX_POSITION, tooth + 10) + 1):
		if posmod(blade, 10) == 0 and tab_tooth(blade, step) == tooth and not stops.has(blade):
			stops.append(blade)
	stops.sort()

func clear_tab_at(stops: Array, target: int, step: int):
	target = MIN_POSITION + roundi(float(target - MIN_POSITION) / step) * step
	for index in range(stops.size() - 1, -1, -1):
		if tab_tooth(stops[index], step) == target:
			stops.remove_at(index)

func set_express(down: bool) -> bool:
	if not down:
		release_exp()
		return true
	if express:
		return true
	express = true
	if strike(EXP_KEY):
		return true
	express = false
	return false

func release_exp():
	express = false
	if queued_key == EXP_KEY:
		queued_key = ""
		record_storage()
	if active.get("key") == EXP_KEY:
		interrupt_travel()

func set_tab_clear(down: bool) -> bool:
	if tab_clear_held == down:
		return true
	tab_clear_held = down
	if active.get("key") in [RETURN_KEY, EXP_KEY]:
		active.clear_transitions.append({"down": down, "phase": phase})
		changed.emit()
		return true
	if down:
		return strike(TAB_CLEAR_KEY)
	changed.emit()
	return true

func locate(target: int) -> bool:
	if has_pending_motion():
		return false
	position = clampi(target, MIN_POSITION, MAX_POSITION)
	margin_released = position < left_margin
	keyboard_locked = is_locked_at(position, right_margin, margin_released)
	changed.emit()
	return true

func timing(name: String) -> float:
	return float(specification.timing[name])

func cycle_duration(cycle: Dictionary) -> float:
	var distance := absf(cycle.destination - cycle.origin)
	match String(cycle.key):
		RETURN_KEY:
			return 0.105 + distance / CARRIER_RETURN_SPEED
		INDEX_KEY:
			return 0.105
		BACKSPACE_KEY, CORRECT_KEY:
			return BACKSPACE_CAM_DEGREES / drive_speed()
		SPACE_KEY:
			return SPACE_CAM_DEGREES / drive_speed()
		TAB_KEY:
			return 0.08 + distance / TAB_SPEED
		EXP_KEY:
			return 0.045 + distance / CARRIER_RETURN_SPEED
	return float(specification["cycle_seconds"])

# During linear case travel or a pause, the maximum occurs at an endpoint.
func wind_down(head: float, home: float, setting: int, seconds: float) -> float:
	var cycles := seconds/float(specification.get("cycle_seconds",.065))
	return maxf(home,head-cycles*Selector.RATE*Selector.PRELOAD[setting])

func settle_springs(seconds: float):
	for i in spring_heads.size():
		spring_heads[i] = wind_down(spring_heads[i],11.*shift_position,i,seconds)

# Keep indexing error downstream of the pulley, including during idle.
func index_after(cycle: Dictionary, setting: int, bias: float, seconds: float) -> float:
	var result := capture_result(cycle,setting)
	var end := captured_spring(cycle,1.,setting,result)
	return bias+wind_down(end.head,11.*cycle.shift,setting,seconds)

func spring_preview(cycle: Dictionary, at: float, setting: int) -> Dictionary:
	var home := 11.*int(cycle.shift)
	var initial: float = cycle.spring_start[setting]-home if cycle.has("spring_start") else 0.
	var state := Selector.spring_state(int(cycle.selector_code.rotate),at,specification.timing,initial,setting)
	state.head += home
	state.initial = initial
	return state

const Capture = preload("res://machines/serena/SerenaCapture.gd")

func capture_result(cycle: Dictionary, setting: int, offset := 0.) -> Dictionary:
	var at := Capture.entry_time(specification.timing)
	var target := 11*int(cycle.shift)+int(cycle.face.rotate)
	var head: float = (target if setting<0 else spring_preview(cycle,at,setting).head)+offset
	var result := Capture.decide(head,target)
	result.entry_time = at
	return result

# Independent T -> t bench only. The shift has paid out 11 teeth of slack.
# Model a temporary bind ending at a fixed time after Shift returns.
# Constant spring torque against viscous drag, starting from rest.
static func free_travel(seconds: float, speed: float, tau := .010) -> float:
	var t := maxf(0.,seconds)
	return speed*(t-tau*(1.-exp(-t/tau)))

func delayed_return(pause_ms: float, hold_ms: float, setting: int, bias: float, wait_ms: float) -> Dictionary:
	var period := float(specification.cycle_seconds)
	var speed: float = Selector.RATE*Selector.PRELOAD[setting]/period
	var entry := Capture.entry_time(specification.timing)
	var exit := lerpf(timing("rotate_detent_clear"),timing("rotate_detent_release"),
		inverse_lerp(timing("rotate_detent_start"),timing("detent_end"),entry))
	var delay := (hold_ms-pause_ms)*.001
	var slack := maxf(0.,11.-free_travel(entry*period-delay,speed))
	var hit := Capture.decide(bias+slack,0)
	# Detent contact arrests motion. Restart only after both restraints clear.
	var available := period-maxf(delay,exit*period)
	hit.end_angle = bias+maxf(0.,slack-free_travel(available,speed))
	hit.after = bias+maxf(0.,slack-free_travel(available+wait_ms*.001,speed))
	hit.eta = INF
	if slack==0.:
		hit.eta = 0.
	elif speed>0.:
		hit.eta = maxf(0.,travel_time(slack,speed)-available)
	return hit

# Position-dependent resistance on the return stroke only. Distances are
# teeth unwound from Shift. Torque is relative to nominal spring torque.
const DRAG_TAU := .010

static func travel_time(distance: float, terminal: float) -> float:
	if distance<=0.: return 0.
	if terminal<=0.: return INF
	var lo := 0.
	var hi := distance/terminal+DRAG_TAU
	for i in 32:
		var mid := (lo+hi)*.5
		if free_travel(mid,terminal,DRAG_TAU)<distance: lo = mid
		else: hi = mid
	return hi

# Start from rest at Shift release or after detent withdrawal. Match velocity
# across the rub boundary. A taut tape limits travel during the shift.
func rub_travel(start: float, seconds: float, pull: float, drag: float, width: float) -> float:
	var scale := Selector.RATE/float(specification.cycle_seconds)
	var remaining := maxf(0.,width-start)
	if pull<=0. or (remaining>0. and pull<=drag*1.01): return start
	var slow := scale*(pull-drag)
	var crossing := travel_time(remaining,slow)
	if seconds<=crossing:
		return start+free_travel(seconds,slow,DRAG_TAU)
	var speed := slow*(1.-exp(-crossing/DRAG_TAU))
	var t := seconds-crossing
	var position := start+remaining+free_travel(t,pull*scale,DRAG_TAU)+speed*DRAG_TAU*(1.-exp(-t/DRAG_TAU))
	if start==0.:
		position = minf(position,11.*seconds/float(specification.shift_seconds))
	return minf(11.,position)

func rub_return(pause_ms: float, drag: float, setting: int, bias: float, wait_ms: float, width := .8) -> Dictionary:
	var period := float(specification.cycle_seconds)
	var pull: float = Selector.PRELOAD[setting]
	var entry := Capture.entry_time(specification.timing)
	var exit := lerpf(timing("rotate_detent_clear"),timing("rotate_detent_release"),
		inverse_lerp(timing("rotate_detent_start"),timing("detent_end"),entry))
	var elapsed := float(specification.shift_seconds)+pause_ms*.001+entry*period
	var start := rub_travel(0.,elapsed,pull,drag,width)
	var hit := Capture.decide(bias+11.-start,0)
	var available := period*(1.-exit)
	hit.end_angle = bias+11.-rub_travel(start,available,pull,drag,width)
	hit.after = bias+11.-rub_travel(start,available+wait_ms*.001,pull,drag,width)
	hit.travel = start
	hit.eta = INF
	if start>=width:
		hit.eta = maxf(0.,travel_time(11.-start,pull*Selector.RATE/period)-available)
	elif pull>drag*1.01:
		var lo := 0.
		var hi := travel_time(11.-start,(pull-drag)*Selector.RATE/period)
		for i in 26:
			var mid := (lo+hi)*.5
			if rub_travel(start,mid,pull,drag,width)<11.: lo = mid
			else: hi = mid
		hit.eta = maxf(0.,hi-available)
	return hit

# Same-case strike from home or immediately after a +5 stroke. Integrate
# clockwise velocity in teeth/s. Tape payout limits spring-driven travel,
# but the powered tape can always pull positive. Stop at first skirt contact.
func keyboard_probe(steps: int, upper: int, pull: float, drag: float, following: bool, dt := .00005, uniform_drag := 0.) -> Dictionary:
	var period := float(specification.cycle_seconds)
	var timing_data: Dictionary = specification.timing
	var stop := Capture.entry_time(timing_data)*period
	var home := 11.*upper
	var target := home+steps
	var t := (timing("restore")-1.)*period if following else 0.
	var head := home+(5. if following else 0.)
	var tape := head
	var velocity := 0.
	var arrival := INF
	while t<stop:
		var next := minf(stop,t+dt)
		if t<0.: next = minf(next,0.)
		var span := next-t
		var command := home+steps*Selector.positive_bail_at(next/period,timing_data)
		if next<0.:
			command = home+5.*Selector.positive_bail_at(1.+next/period,timing_data)
		var rub := uniform_drag+(drag if head>10.2 and head<=11. else 0.)
		if velocity>0. or pull>rub*1.01:
			velocity = maxf(0.,velocity+span*((pull-rub)*Selector.RATE/period-velocity)/DRAG_TAU)
		head -= velocity*span
		if head<=command:
			head = command
			velocity = clampf((tape-command)/span,0.,velocity)
		tape = command
		t = next
		if t>=0. and steps<0 and is_inf(arrival) and absf(head-target)<=Capture.PLAY:
			arrival = t*1000.
	return {"head":head,"arrival":arrival}

# Virtual dynamometer, same pulley angle at equal nonzero speeds in each
# direction. Signed tape torque in units of nominal spring torque. A negative
# return reading would require pushing the tape, so reject that probe.
func torque_pair(pull: float, friction: float, speed: float) -> Dictionary:
	var damping := speed*float(specification.cycle_seconds)/Selector.RATE
	var loss := friction+damping
	return {"speed":speed,"outward":pull+loss,"returning":pull-loss,
		"valid":speed>0. and pull>1.01*friction and pull>loss}

# At the middle of a positive smoothstep rise the tape is taut, speed
# peaks and acceleration is zero. No inertia term at this instant.
func outward_midpoint(steps: int, pull: float, friction: float) -> float:
	var rise := timing("select_end")-timing("select_start")
	var speed := 1.5*steps/(rise*float(specification.cycle_seconds))
	return torque_pair(pull,friction,speed).outward

static func infer_torque(a: Dictionary, b: Dictionary) -> Dictionary:
	if not a.valid or not b.valid or is_equal_approx(a.speed,b.speed): return {}
	var loss_a: float = (a.outward-a.returning)*.5
	var loss_b: float = (b.outward-b.returning)*.5
	var slope: float = (loss_b-loss_a)/(b.speed-a.speed)
	return {"pull":(a.outward+a.returning+b.outward+b.returning)*.25,
		"friction":loss_a-slope*a.speed,"damping":slope}

func captured_spring(cycle: Dictionary, at: float, setting: int, result: Dictionary) -> Dictionary:
	var state := spring_preview(cycle,at,setting)
	var exit := lerpf(timing("rotate_detent_clear"),timing("rotate_detent_release"),
		inverse_lerp(timing("rotate_detent_start"),timing("detent_end"),result.entry_time))
	if at<=result.entry_time: return state
	# Keep the pulley at first contact through withdrawal. Play between
	# ball sockets permits the skirt to center independently of the tape.
	var command: float = state.head-state.slack
	var floor_angle: float = result.entry-maxf(0.,at-exit)*Selector.RATE*state.pull
	state.head = maxf(state.head,floor_angle)
	state.slack = maxf(0.,state.head-command)
	if state.slack>.000001: state.tension = 0.
	return state

func tick(seconds: float):
	if seconds <= 0.0 or not is_finite(seconds) or active.get("hand_driven", false):
		return
	# These three keylevers work even with both shafts at rest.
	if active.get("key", "") in [TAB_SET_KEY, TAB_CLEAR_KEY, MARGIN_RELEASE_KEY]:
		var duration := cycle_duration(active)
		var remaining := (1.0 - phase) * duration
		var spent := minf(seconds, remaining)
		turn_drive(motor.advance(spent, powered, drive_speed(), operational_angle))
		advance_cycle(1.0 if spent == remaining else phase + spent / duration)
		tick(seconds - spent)
		return
	var elapsed := seconds
	seconds = motor.advance(seconds, powered, drive_speed(), operational_angle) / drive_speed()
	if active.is_empty(): settle_springs(maxf(0.,elapsed-seconds))
	while seconds > 0.0:
		if active.is_empty():
			if not powered:
				settle_springs(seconds)
				turn_drive(seconds * drive_speed())
				return
			var shift_seconds := float(specification.get("shift_seconds", 0.075))
			var needed := absf(float(shift_requested) - shift_position) * shift_seconds
			var spent := minf(seconds, needed)
			if spent > 0.0:
				var direction := 1 if shift_requested else -1
				if shift_motion != direction:
					shift_motion = direction
					shift_engaged.emit()
			shift_position = move_toward(shift_position, float(shift_requested), spent / shift_seconds)
			settle_springs(spent)
			seconds -= spent
			if shift_settled():
				shift_motion = 0
			if not shift_settled() or queued_key.is_empty():
				settle_springs(seconds)
				turn_drive((seconds + spent) * drive_speed())
				return
			turn_drive(spent * drive_speed())
			shift_position = float(shift_requested)
			var key := queued_key
			queued_key = ""
			if not strike(key):
				return
		var duration := cycle_duration(active)
		var remaining := (1.0 - phase) * duration
		var advance := minf(seconds, remaining)
		turn_drive(advance * drive_speed())
		advance_cycle(1.0 if advance == remaining else phase + advance / duration)
		seconds -= advance
		if active.is_empty() and powered and space_stored:
			space_stored = false
			engage_key(SPACE_KEY, false, true)
		elif active.is_empty() and powered and shift_settled() and not queued_key.is_empty():
			var stored := queued_key
			queued_key = ""
			strike(stored)

func drive_speed() -> float:
	return 180.0 / float(specification.get("cycle_seconds", 0.065))

func turn_drive(degrees: float):
	belt_travel += degrees
	operational_angle = fposmod(operational_angle + degrees, 360.0)

func turn_by_hand(degrees: float) -> bool:
	if powered or maxf(motor.speed, motor.output_speed) > 0.0 or not is_finite(degrees) or degrees <= 0.0:
		return false
	if not active.is_empty() and not active.get("hand_driven", false):
		return false
	while degrees > 0.0:
		if active.is_empty():
			if queued_key.is_empty():
				turn_drive(degrees)
				break
			var key := queued_key
			queued_key = ""
			if not engage_key(key, true) or active.is_empty():
				turn_drive(degrees)
				break
		var cycle_degrees := cycle_duration(active) * drive_speed()
		var remaining := (1.0 - phase) * cycle_degrees
		var advance := minf(degrees, remaining)
		turn_drive(advance)
		advance_cycle(1.0 if advance == remaining else phase + advance / cycle_degrees)
		degrees -= advance
		if active.is_empty() and not queued_key.is_empty():
			var stored := queued_key
			queued_key = ""
			engage_key(stored, true)
	return true

func advance_cycle(next: float):
	# An engaged cycle finishes as the drive coasts after power is switched off.
	var previous := phase
	phase = next
	var key: String = active.key
	if active.feed:
		if previous < FEED_END and phase >= FEED_END:
			line = active.next_line
			platen_turn = active.next_platen_turn
			ratchet_turn = active.next_ratchet_turn
			indexed.emit(active)
		var travel_position := roundi(carrier_position(active, phase))
		if key == RETURN_KEY and tab_clear_held:
			sweep_tab_stops(position, travel_position)
		move_carrier(travel_position, false)
	elif active.backspace:
		if previous < BACKSPACE_ARM and phase >= BACKSPACE_ARM and active.key == CORRECT_KEY:
			correction_armed = true
		if previous < BACKSPACE_END and phase >= BACKSPACE_END:
			move_carrier(active.destination, false)
			backspaced.emit(active)
	elif key == TAB_KEY or key == EXP_KEY:
		var travel_position := roundi(carrier_position(active, phase))
		if key == EXP_KEY and tab_clear_held:
			sweep_tab_stops(position, travel_position)
		move_carrier(travel_position, key == TAB_KEY)
		if key == TAB_KEY and phase >= 1.0:
			tabbed.emit(active)
	elif key == SPACE_KEY:
		if previous < SPACE_ESCAPE and phase >= SPACE_ESCAPE:
			if active.correction_armed_before:
				correction_armed = false
			move_carrier(active.destination, true)
			if active.destination != active.origin:
				escaped.emit(active)
	elif key == TAB_SET_KEY or key == TAB_CLEAR_KEY or key == MARGIN_RELEASE_KEY:
		if previous < 0.45 and phase >= 0.45:
			if key == TAB_SET_KEY:
				set_tab_at(tab_stops, position, column_step())
			elif key == TAB_CLEAR_KEY:
				clear_tab_at(tab_stops, position, column_step())
			elif key == MARGIN_RELEASE_KEY and (keyboard_locked or position == left_margin):
				margin_released = true
				keyboard_locked = false
	else:
		if previous < timing("contact") and phase >= timing("contact"):
			var medium := "tape" if bool(active.correcting) else "ribbon"
			var media_step := correction_feed if active.correcting else print_count
			var media_track := 0 if active.correcting else print_count % 3
			active.media_step = media_step
			active.media_track = media_track
			var interval := Vector2(0., 1.)
			var advance_at_contact := smoothstep(TAPE_TAKEUP_START, TAPE_TAKEUP_END, timing("contact")) / 3.0 if active.correcting else 0.0
			if not media_inventory.available_at(medium, advance_at_contact):
				interval = Vector2.ZERO
			elif medium_at_contact.is_valid():
				interval = medium_at_contact.call(medium)
			if interval.y > interval.x:
				media_inventory.record_contact(medium, media_track)
			if paper_loaded:
				active.paper_offset = paper_offset
				active.paper_skew = paper_skew
				active.half_retreat = half_retreat(active.origin)
				var mark := {"position": active.origin - active.half_retreat, "line": active.line, "face": active.face.glyph,
					"media_step": media_step, "media_track": media_track}
				if active.impression_setting != 3:
					mark.impression_setting = active.impression_setting
				if active.paper_offset != 0.0:
					mark.paper_offset = active.paper_offset
				if active.paper_skew != 0.0:
					mark.paper_skew = active.paper_skew
				if paper_grip_at_contact.is_valid():
					var grip: Vector2 = paper_grip_at_contact.call(int(mark.position))
					if not grip.is_zero_approx():
						active.grip_registration = grip
						mark.grip_dx = grip.x
						mark.grip_feed = grip.y
				if interval != Vector2(0., 1.):
					mark.media_top = clampf(interval.x, 0., 1.)
					mark.media_bottom = clampf(interval.y, mark.media_top, 1.)
				if active.correcting:
					mark.kind = "lift"
				if Ink.footprint(mark, Ink.SPECIMEN_BASELINE, Ink.stock_bounds(active.postcard)).has_area():
					impressions.append(mark)
					active.paper_contact = true
			contacted.emit(active)
		if previous < timing("escape") and phase >= timing("escape"):
			if active.correcting:
				# The trigger resets the latch without moving the carrier.
				correction_armed = false
			else:
				move_carrier(active.destination, true)
				escaped.emit(active)
	phase_advanced.emit(active, previous, phase)
	if phase >= 1.0:
		if active.correcting:
			correction_feed += 1
		if not active.face.is_empty():
			print_count += 1
			media_inventory.advance(print_count, correction_feed)
		finish_cycle()

func finish_cycle():
	if not active.get("selector_code",{}).is_empty():
		for i in spring_heads.size():
			spring_heads[i] = captured_spring(active,1.,i,capture_result(active,i)).head
	else:
		settle_springs(cycle_duration(active)*phase)
	active["rotor_offset"] = motor.pickup_offset
	if active.key == RETURN_KEY and position == left_margin:
		margin_released = false
	last = active
	cycle_finished.emit(last)
	active = {}
	phase = 1.0
	changed.emit()

func interrupt_travel():
	var step := UNITS_PER_INCH / float(active.pitch)
	var start: int = active.origin
	var end: int = active.destination
	var physical := carrier_position(active, phase)
	position = clampi(start + roundi((physical - start) / step) * int(step), mini(start, end), maxi(start, end))
	margin_released = released_at(active, position, phase)
	keyboard_locked = is_locked_at(position, right_margin, margin_released)
	active.travel_fraction = phase
	active["interrupted_position"] = position
	active["interrupted_line"] = line
	active["interrupted_platen_turn"] = platen_turn
	active["interrupted_ratchet_turn"] = ratchet_turn
	finish_cycle()

func sweep_tab_stops(from: int, to: int):
	if to > from:
		return
	for index in range(tab_stops.size() - 1, -1, -1):
		var stop := tab_stops[index]
		var tooth := tab_tooth(stop, column_step())
		if tooth >= to and tooth <= from:
			active.cleared_stops.append({"stop": stop, "phase": phase_at_position(active, tooth)})
			tab_stops.remove_at(index)

func move_carrier(target: int, warn: bool):
	var old := position
	position = target
	if warn and old < active.bell_at and target >= active.bell_at:
		if float(active.bell_phase) < 0.0:
			active.bell_phase = phase_at_position(active, active.bell_at) if active.key == TAB_KEY else escape_phase(active)
			bell_rang.emit(active)
	margin_released = released_at(active, target, phase)
	keyboard_locked = is_locked_at(target, right_margin, margin_released)

func released_at(cycle: Dictionary, at_position: int, at_phase: float) -> bool:
	match String(cycle.key):
		MARGIN_RELEASE_KEY:
			return cycle.margin_released_before or (at_phase >= 0.45 and (cycle.keyboard_locked_before or cycle.origin == cycle.left_margin))
		RETURN_KEY:
			if at_phase >= 1.0:
				return at_position < int(cycle.left_margin)
	var released: bool = cycle.margin_released_before
	if cycle.origin < cycle.left_margin and at_position >= cycle.left_margin:
		return false
	if cycle.origin >= cycle.right_margin and at_position < cycle.right_margin:
		return false
	if cycle.origin == cycle.left_margin and at_position > cycle.left_margin:
		return false
	return released

func is_locked_at(at_position: int, stop: int, released: bool) -> bool:
	return at_position >= stop and not released

func carrier_position(cycle: Dictionary, at: float) -> float:
	if at >= 1.0 and cycle.has("interrupted_position"):
		return float(cycle.interrupted_position)
	at *= float(cycle.travel_fraction)
	match String(cycle.key):
		RETURN_KEY:
			var travel := maxf(0.0, at * cycle_duration(cycle) - 0.055) * CARRIER_RETURN_SPEED
			return maxf(cycle.destination, cycle.origin - travel)
		TAB_KEY:
			var contact := float(cycle.tab_contact)
			if at <= 0.72:
				return lerpf(cycle.origin, contact, smoothstep(0.09, 0.72, at))
			var drop := minf(cycle.destination, contact + TAB_PAWL_DROP)
			if at <= 0.85:
				return lerpf(contact, drop, inverse_lerp(0.72, 0.85, at))
			return lerpf(drop, cycle.destination, smoothstep(0.85, 0.96, at))
		EXP_KEY:
			var distance := maxf(0.0, (at * cycle_duration(cycle) - 0.025) * CARRIER_RETURN_SPEED)
			return maxf(cycle.destination, cycle.origin - distance)
		BACKSPACE_KEY, CORRECT_KEY:
			return lerpf(cycle.origin, cycle.destination, backspace_progress(cycle, at))
	return lerpf(cycle.origin, cycle.destination, smoothstep(escape_phase(cycle), escape_end(cycle), at))

func escape_phase(cycle: Dictionary) -> float:
	return SPACE_ESCAPE if cycle.key == SPACE_KEY else timing("escape")

func escape_end(cycle: Dictionary) -> float:
	return SPACE_ESCAPE_END if cycle.key == SPACE_KEY else timing("escape_end")

func backspace_engagement(cycle: Dictionary) -> float:
	return BACKSPACE_DRIVE_10 if int(cycle.pitch) == 10 else BACKSPACE_DRIVE_12

func backspace_progress(cycle: Dictionary, at: float) -> float:
	return smoothstep(backspace_engagement(cycle), BACKSPACE_END, at)

func phase_at_position(cycle: Dictionary, target: int) -> float:
	var low := 0.0
	var high := 1.0
	var moving_right: bool = cycle.destination > cycle.origin
	for iteration in range(16):
		var middle := (low + high) / 2.0
		var position_at_middle := carrier_position(cycle, middle)
		if (moving_right and position_at_middle < target) or (not moving_right and position_at_middle > target):
			low = middle
		else:
			high = middle
	return (low + high) / 2.0

func half_retreat(at_position: float) -> int:
	return mini(roundi(half_backspace * column_step() * 0.5), maxi(0, floori(at_position - MIN_POSITION)))

func pose(cycle: Dictionary, at: float) -> Dictionary:
	var result := _drive_pose(cycle, at)
	var offset := half_retreat(result.position)
	if not cycle.is_empty() and cycle != active:
		offset = int(cycle.get("half_retreat", 0))
	if offset > 0:
		result.position = maxf(MIN_POSITION, float(result.position) - offset)
	return result

func _drive_pose(cycle: Dictionary, at: float) -> Dictionary:
	var base := {"impression_setting": impression_setting, "position": position, "tilt": 0.0, "rotate": 11.0 * shift_position,
		"belt_travel": belt_travel, "motor_angle": motor.angle, "motor_pawl": motor.pawl,
		"drive_angle": operational_angle, "clutch_release": 0.0, "latch_pawl": 0.0,
		"check_pawl": 0.0, "sleeve_lead": 0.0, "lockout_clear": powered or hand_lockout_held,
		"ribbon": 0.0, "detent": 0.0, "tilt_detent": 0.0, "rotate_detent": 0.0,
		"ribbon_lift": 0.0, "ribbon_feed": 0.0, "ribbon_feed_pawl": 0.0, "ribbon_position": float(print_count),
		"ribbon_material_step": minf(media_inventory.material_step("ribbon"), media_inventory.material_limit("ribbon")),
		"ribbon_track": print_count % 3,
		"tape_lift": 0.0, "tape_feed": 0.0, "tape_feed_pawl": 0.0, "tape_position": float(correction_feed),
		"tape_material_step": minf(media_inventory.material_step("tape"), media_inventory.material_limit("tape")),
		"rocker": 0.0, "shaft": 180.0 * print_count,
		"correction_lift": 0.0, "correction_key": 0.0, "backspace": 0.0, "backspace_keylever": 0.0,
		"backspace_latch": 0.0, "backspace_cam": 0.0, "backspace_follower": 0.0,
		"backspace_bellcrank": 0.0, "backspace_pawl": 0.0, "backspace_driver": 0.0,
		"backspace_ratchet": 0.0, "backspace_index_inhibit": 0.0,
		"correction_latch": float(correction_armed), "correction_inhibit": float(correction_armed),
		"line": float(line), "index_key": 0.0, "return_key": 0.0, "feed_pawl": 0.0, "return_drive": float(express and cycle.is_empty()), "return_latch": 0.0, "return_cam": 0.0,
		"platen_turn": platen_turn, "line_spacing": line_spacing,
		"ratchet_turn": ratchet_turn, "platen_variable": float(platen_variable),
		"platen_detent_release": float(platen_detent_released), "paper_release": float(paper_released),
		"copy_setting": copy_setting, "paper_edge_guide": paper_edge_guide,
		"paper_offset": paper_offset, "paper_skew": paper_skew, "bail_left_x": bail_left_x, "bail_right_x": bail_right_x,
		"paper_bail": float(bail_open), "paper_loaded": paper_loaded, "postcard": postcard,
		"correction_armed": float(correction_armed), "correction_feed": float(correction_feed),
		"space_key": 0.0, "space_interposer": 0.0, "space_latch": 0.0, "space_drive": 0.0,
		"space_blocked": 0.0, "space_cam": 0.0, "space_stored": false,
		"tab_key": 0.0, "tab_set_key": 0.0, "tab_clear_key": float(tab_clear_held),
		"margin_release_key": 0.0, "exp_key": float(express), "bell_hammer": 0.0,
		"left_margin": left_margin, "right_margin": right_margin, "pitch": pitch,
		"tab_stops": tab_stops.duplicate(), "keyboard_locked": keyboard_locked, "margin_released": margin_released}
	var selector_code: Dictionary = cycle.get("selector_code", {})
	var selector_key := String(cycle.key) if not selector_code.is_empty() else ""
	base.selector = Selector.pose(selector_key, selector_code, at, specification.get("timing", {}))
	base.storage = storage_pose(cycle, at)
	if cycle.is_empty():
		return base
	var key: String = cycle.key
	var travel_at := at * float(cycle.travel_fraction)
	base.operating_key = key
	if not cycle.face.is_empty():
		base.space_blocked = maxf(float(base.storage.space_stored),
			stroke(at, 0.0, 0.08, 0.95, 1.0))
		base.space_stored = base.storage.space_stored
		if base.space_stored:
			base.space_key = 0.7
			base.space_interposer = 0.20
	if cycle != active:
		var drive_travel := cycle_duration(cycle) * drive_speed() * travel_at
		base.drive_angle = float(cycle.get("drive_start", 0.0)) + drive_travel
		base.belt_travel = float(cycle.get("belt_start", 0.0)) + drive_travel
		if not cycle.get("hand_driven", false) and cycle.get("power_at_release", false):
			base.motor_angle = float(cycle.get("rotor_offset", 0.0)) + base.drive_angle
			base.motor_pawl = 1.0
		else:
			base.motor_angle = float(cycle.get("rotor_start", 0.0))
			base.motor_pawl = float(cycle.get("pawl_start", 0.0))
	base.lockout_clear = powered or hand_lockout_held if cycle == active else bool(cycle.get("power_at_release", false) or cycle.get("hand_driven", false))
	base.left_margin = cycle.left_margin
	base.right_margin = cycle.right_margin
	base.pitch = cycle.pitch
	base.impression_setting = int(cycle.get("impression_setting", 3))
	base.tab_stops = cycle.tab_stops_before.duplicate()
	base.position = carrier_position(cycle, at)
	var margin_position := roundi(base.position)
	if key == SPACE_KEY or not cycle.face.is_empty():
		margin_position = int(cycle.destination) if at >= escape_phase(cycle) else int(cycle.origin)
	base.margin_released = released_at(cycle, margin_position, travel_at)
	base.keyboard_locked = is_locked_at(margin_position, int(cycle.right_margin), base.margin_released)
	var bell_at := float(cycle.bell_phase)
	if bell_at >= 0.0:
		base.bell_hammer = stroke(travel_at, bell_at - 0.09, bell_at, bell_at + 0.01, bell_at + 0.09)
	var button := stroke(at, 0.0, 0.25, 0.60, 0.94)
	base.tab_clear_key = float(cycle.tab_clear_before)
	for transition in cycle.clear_transitions:
		if travel_at >= float(transition.phase):
			base.tab_clear_key = float(transition.down)
	for clear in cycle.cleared_stops:
		if travel_at + 0.00002 >= float(clear.phase) or at >= 1.0:
			base.tab_stops.erase(clear.stop)
	base.rotate = 11.0 * cycle.shift
	base.shaft = 180.0 * int(cycle.print_count)
	base.correction_feed = float(cycle.correction_feed)
	base.ribbon_position = float(cycle.print_count)
	base.ribbon_material_step = minf(float(cycle.get("ribbon_material_step", cycle.print_count)),
		float(cycle.get("ribbon_material_limit", INF)))
	base.ribbon_track = int(cycle.print_count) % 3
	base.tape_position = float(cycle.correction_feed)
	base.tape_material_step = minf(float(cycle.get("tape_material_step", cycle.correction_feed)),
		float(cycle.get("tape_material_limit", INF)))
	base.correction_armed = float(cycle.correction_armed_before)
	base.correction_latch = base.correction_armed
	base.correction_inhibit = base.correction_armed
	base.line = float(cycle.line)
	base.platen_turn = float(cycle.platen_turn)
	base.ratchet_turn = float(cycle.ratchet_turn)
	base.platen_variable = float(cycle.platen_variable)
	base.line_spacing = float(cycle.line_spacing)
	for field in ["copy_setting", "paper_edge_guide", "paper_offset", "paper_skew", "bail_left_x", "bail_right_x"]:
		base[field] = cycle.get(field, base[field])
	base.paper_loaded = cycle.paper_loaded
	base.postcard = cycle.get("postcard", false)
	base.paper_release = float(cycle.paper_release)
	base.paper_bail = float(cycle.paper_bail)
	base.platen_detent_release = float(cycle.platen_detent_release)
	if key == SPACE_KEY or not cycle.face.is_empty():
		var trip := escape_phase(cycle)
		var follower := stroke(at, trip - .09, trip, trip + .03, escape_end(cycle))
		var raised := stroke(at, trip - .06, trip - .025, trip - .018, trip)
		var step := float(cycle.destination - cycle.origin)
		base.escape_follower = follower if key != SPACE_KEY else 0.0
		base.escape_trigger = follower
		base.escape_pawl = 0.0 if cycle.correction_armed_before else raised
		base.escape_slide = step * smoothstep(trip - .025, trip - .015, at) - (base.position - cycle.origin)
		if key == SPACE_KEY and cycle.correction_armed_before:
			base.correction_armed = 1.0 - smoothstep(trip, escape_end(cycle), at)
			base.correction_latch = base.correction_armed
			base.correction_inhibit = base.correction_armed
	if key == SPACE_KEY:
		base.space_key = button
		base.space_cam = at
		base.space_interposer = stroke(at, 0.0, 0.12, 0.58, 0.90)
		if cycle.get("from_space_storage", false):
			# Continue from the held lug when the print interlock clears.
			base.space_key = maxf(button, 0.70 * (1.0 - smoothstep(0.60, 0.94, at)))
			base.space_interposer = maxf(base.space_interposer, 0.20 * (1.0 - smoothstep(0.58, 0.90, at)))
		base.space_latch = stroke(at, 0.06, 0.20, 0.62, 0.90)
		base.space_drive = stroke(at, 0.23, SPACE_ESCAPE, 0.55, 0.82)
		return base
	if key == TAB_KEY:
		base.tab_key = button
		var contact := float(cycle.tab_contact)
		var overrun := maxf(0.0, base.position - contact)
		base.tab_lever = stroke(travel_at, 0.00, 0.08, 0.89, 0.93)
		base.tab_latch = stroke(travel_at, 0.05, 0.09, 0.88, 0.90)
		base.tab_lever_slide = -overrun * (1.0 - smoothstep(0.92, 0.98, travel_at))
		base.escape_pawl = stroke(travel_at, 0.02, 0.09, 0.85, 0.88)
		var extension := minf(1.6, maxf(0.0, cycle.destination - contact - TAB_PAWL_DROP))
		base.escape_slide = minf(extension, maxf(0.0, cycle.destination - base.position)) * smoothstep(0.04, 0.09, travel_at)
		return base
	if key == EXP_KEY:
		base.exp_key = smoothstep(0.0, 0.15, at) if cycle == active and express else stroke(at, 0.0, 0.15, 0.88, 1.0)
		base.return_drive = base.exp_key
		return base
	if key == TAB_SET_KEY or key == TAB_CLEAR_KEY:
		if key == TAB_SET_KEY:
			base.tab_set_key = button
			if at >= 0.45:
				set_tab_at(base.tab_stops, cycle.origin, UNITS_PER_INCH / int(cycle.pitch))
		else:
			base.tab_clear_key = maxf(button, float(tab_clear_held and cycle == active))
			if at >= 0.45:
				clear_tab_at(base.tab_stops, cycle.origin, UNITS_PER_INCH / int(cycle.pitch))
		return base
	if key == MARGIN_RELEASE_KEY:
		base.margin_release_key = button
		return base
	if cycle.feed:
		var key_travel := stroke(travel_at, 0.0, FEED_START, 0.36, 0.54)
		if key == RETURN_KEY:
			base.return_key = key_travel
			var seconds := travel_at * cycle_duration(cycle)
			base.return_cam = clampf(seconds / 0.105, 0.0, 1.0)
			var arrival := 0.055 + absf(cycle.destination - cycle.origin) / CARRIER_RETURN_SPEED
			base.return_latch = stroke(seconds, 0.015, 0.055, arrival, arrival + 0.024)
			if at >= 1.0 and cycle.has("interrupted_position"):
				base.return_latch = 0.0
			base.return_drive = base.return_latch
		else:
			base.index_key = key_travel
		base.feed_pawl = stroke(travel_at, 0.12, FEED_END, FEED_END, 0.94)
		var feed_progress := smoothstep(FEED_START, FEED_END, travel_at)
		base.line = lerpf(cycle.line, cycle.next_line, feed_progress)
		base.platen_turn = lerpf(cycle.platen_turn, cycle.next_platen_turn, feed_progress)
		base.ratchet_turn = lerpf(cycle.ratchet_turn, cycle.next_ratchet_turn, feed_progress)
		if at >= 1.0 and cycle.has("interrupted_line"):
			base.line = float(cycle.interrupted_line)
			base.platen_turn = float(cycle.interrupted_platen_turn)
			base.ratchet_turn = float(cycle.interrupted_ratchet_turn)
		return base
	if cycle.backspace:
		var engagement := backspace_engagement(cycle)
		var travel := backspace_progress(cycle, at)
		var restoring := 1.0 - smoothstep(0.73, 0.95, at)
		base.backspace_keylever = button
		base.backspace = button if key == BACKSPACE_KEY else 0.0
		base.correction_key = button if key == CORRECT_KEY else 0.0
		base.backspace_cam = at
		base.backspace_latch = stroke(at, 0.06, 0.21, BACKSPACE_END, 0.90)
		base.backspace_index_inhibit = stroke(at, 0.09, 0.22, 0.75, 0.93)
		base.backspace_follower = stroke(at, BACKSPACE_START, BACKSPACE_END, 0.73, 0.95)
		base.backspace_bellcrank = base.backspace_follower
		base.backspace_pawl = stroke(at, BACKSPACE_START, engagement, 0.71, 0.82)
		base.backspace_driver = travel * restoring
		base.backspace_ratchet = float(cycle.origin - cycle.destination) * travel
		if key == CORRECT_KEY:
			base.correction_armed = maxf(base.correction_armed, smoothstep(0.04, BACKSPACE_ARM, at))
			base.correction_latch = base.correction_armed
			base.correction_inhibit = base.correction_armed
		return base
	var contact := timing("contact")
	var rocker := stroke(at, timing("rocker_start"), contact, contact, timing("rocker_end"))
	base.tilt = base.selector.tilt_output
	base.rotate += base.selector.rotate_output
	# One cam permits both spring-driven strokes. Tilt bottoms first and
	# allows rotate to seat. The high side of the cam withdraws both again.
	# IBM service manual PDF pp. 42, 47, 60–61, 66. The phase values are fitted.
	base.tilt_detent = stroke(at, timing("detent_start"), timing("tilt_detent_seat"),
		timing("tilt_detent_release"), timing("restore"))
	base.rotate_detent = stroke(at, timing("rotate_detent_start"), timing("detent_end"),
		timing("rotate_detent_release"), timing("rotate_detent_clear"))
	base.detent = minf(base.tilt_detent, base.rotate_detent)
	base.print_follower = rocker
	base.rocker = rocker
	if at >= timing("rocker_start") and at < contact:
		# Same cam and contact point for every setting. The regulator changes
		# the rocker velocity at the end of its approach. The last part
		# of the approach models a short unpowered flight.
		var approach := inverse_lerp(timing("rocker_start"), contact, at)
		var flight_start := 0.84
		var velocity := 0.50 + 0.15 * (int(base.impression_setting) - 3)
		var powered_end := 1.0 - velocity * (1.0 - flight_start)
		if approach < flight_start:
			var u := approach / flight_start
			base.rocker = powered_end * smoothstep(0.0, 1.0, u) + velocity * flight_start * u * u * (u - 1.0)
		else:
			base.rocker = 1.0 - velocity * (1.0 - approach)
	base.shaft += 180.0 * at
	# The key has already tripped the pawl when the shaft starts. The cam
	# puts the latch back into the path of the following sleeve step.
	base.latch_pawl = 1.0 - smoothstep(0.09, 0.29, at)
	base.clutch_release = 1.0 - smoothstep(0.30, 0.72, at)
	base.check_pawl = at * (1.0 - smoothstep(0.97, 1.0, at))
	# The sleeve leads the shaft very slightly while the spring is gripping.
	# It reaches the stop first; the shaft takes up the remaining travel.
	base.sleeve_lead = minf(2.0 * smoothstep(0.0, 0.04, at), 180.0 * (1.0 - at))
	# The print sleeve withdraws the ribbon pawl early. The wheel advances
	# one window on the pawl's return, after the impression.
	base.ribbon_lift = stroke(at, timing("ribbon_start"), timing("ribbon_end"), timing("restore"), 0.96)
	base.ribbon_feed = smoothstep(RIBBON_FEED_START, RIBBON_FEED_END, at)
	base.ribbon_feed_pawl = smoothstep(0.05, 0.28, at) - base.ribbon_feed
	base.ribbon_position += base.ribbon_feed
	base.ribbon_material_step = minf(base.ribbon_material_step + base.ribbon_feed, float(cycle.get("ribbon_material_limit", INF)))
	if at >= RIBBON_FEED_END:
		base.ribbon_track = (int(cycle.print_count) + 1) % 3
	base.ribbon = base.ribbon_lift
	if cycle.correcting:
		# The tape rises between the ribbon and the sheet. Its two-lobed
		# feed cam takes up slack before contact and winds the tape afterward.
		base.tape_lift = stroke(at, TAPE_LIFT_START, TAPE_LIFT_PEAK, TAPE_LIFT_FALL, TAPE_LIFT_REST)
		var takeup := smoothstep(TAPE_TAKEUP_START, TAPE_TAKEUP_END, at)
		var wind := smoothstep(TAPE_WIND_START, TAPE_WIND_END, at)
		base.tape_feed = (takeup + 2.0 * wind) / 3.0
		base.tape_feed_pawl = (smoothstep(0.07, 0.24, at) - takeup) / 2.0 + smoothstep(0.51, 0.66, at) - wind
		base.tape_position += base.tape_feed
		base.tape_material_step = minf(base.tape_material_step + base.tape_feed, float(cycle.get("tape_material_limit", INF)))
		base.correction_lift = base.tape_lift
		base.correction_feed = base.tape_position
		base.correction_armed = 1.0 - smoothstep(timing("escape"), timing("escape_end"), at)
		base.correction_latch = base.correction_armed
		base.correction_inhibit = base.correction_armed
	return base

static func stroke(phase_at: float, rise: float, peak: float, fall: float, rest: float) -> float:
	return smoothstep(rise, peak, phase_at) * (1.0 - smoothstep(fall, rest, phase_at))
