extends RefCounted
## Stores the settled machine, its current sheet, and the finished sheets.

const Cycle = preload("res://machines/serena/SelectricCycle.gd")
const PaperFlex = preload("res://machines/serena/SerenaPaperFlex.gd")
const Service = preload("res://machines/serena/SerenaService.gd")
const MediaGrab = preload("res://machines/serena/SerenaMediaGrab.gd")
const MediaInventory = preload("res://machines/serena/SerenaMediaInventory.gd")
const AUTOSAVE_PATH := "user://current.serena"
const VERSION := 1
const MAX_PAGE_DIMENSION := 5000
const MAX_PAGE_PIXELS := 16_000_000
const FLAGS := [
	"powered", "platen_detent_released", "platen_variable", "paper_loaded",
	"paper_released", "bail_open", "correction_armed", "margin_released",
]
const FLOAT_FIELDS := ["line", "line_spacing", "platen_turn", "ratchet_turn"]
const ADJUSTMENT_DEFAULTS := {"copy_setting": 0, "impression_setting": 3}
const REGISTRATION_DEFAULTS := {"paper_edge_guide": 0.0, "paper_offset": 0.0, "paper_skew": 0.0, "bail_left_x": -14.1, "bail_right_x": 11.6}
const INTEGER_FIELDS := ["pitch", "position", "print_count", "correction_feed", "left_margin", "right_margin"]

static func save_file(path: String, mechanism: Cycle, finished_pages: Array[String],
		preserve_backup := false, media_state: Dictionary = {}) -> bool:
	if mechanism.has_pending_motion():
		return false
	var state := {}
	for field in FLAGS + FLOAT_FIELDS + INTEGER_FIELDS + REGISTRATION_DEFAULTS.keys() + ADJUSTMENT_DEFAULTS.keys():
		state[field] = mechanism.get(field)
	state.tab_rack = "universal"
	state.tab_stops = mechanism.tab_stops
	state.impressions = mechanism.impressions
	if not mechanism.paper_flex_state.is_empty():
		state.paper_flex_state = mechanism.paper_flex_state
	if not media_state.is_empty(): state.media = media_state
	state.media_inventory = mechanism.media_inventory.snapshot()
	state.shift_locked = mechanism.shift_locked
	state.shift_position = mechanism.shift_position
	if not valid_state(state):
		return false
	var document := {"version": VERSION, "machine_id": "serena", "state": state, "finished_pages": finished_pages}
	return write_with_backup(path, JSON.stringify(document, "", true, true), preserve_backup)

static func load_file(path: String, mechanism: Cycle, finished_pages: Array[String], media_out: Dictionary = {}) -> bool:
	var document := read_document(path)
	if document.is_empty():
		return false
	var state: Dictionary = document.state
	for encoded in document.finished_pages:
		if not encoded is String or decode_page(encoded) == null:
			return false
	for field in FLAGS:
		mechanism.set(field, state[field])
	for field in FLOAT_FIELDS:
		mechanism.set(field, float(state[field]))
	for field in REGISTRATION_DEFAULTS:
		mechanism.set(field, float(state.get(field, REGISTRATION_DEFAULTS[field])))
	for field in ADJUSTMENT_DEFAULTS:
		mechanism.set(field, int(state.get(field, ADJUSTMENT_DEFAULTS[field])))
	for field in INTEGER_FIELDS:
		mechanism.set(field, int(state[field]))
	mechanism.media_inventory.restore(state.get("media_inventory",{}),mechanism.print_count,mechanism.correction_feed)
	media_out.clear()
	media_out.merge(state.get("media",{}))
	mechanism.tab_stops.clear()
	if state.get("tab_rack", "") == "universal":
		mechanism.tab_stops.assign(state.tab_stops)
	else:
		for stop in state.tab_stops:
			mechanism.set_tab_at(mechanism.tab_stops, int(stop), 10 if int(stop) % 10 == 0 else 12)
	for mark in state.impressions:
		mark.position = int(mark.position)
		mark.line = float(mark.line)
		if mark.has("media_step"):
			mark.media_step = int(mark.media_step)
			mark.media_track = int(mark.media_track)
	mechanism.paper_flex_state = state.get("paper_flex_state", {})
	mechanism.impressions.assign(state.impressions)
	mechanism.active.clear()
	mechanism.queued_key = ""
	mechanism.space_stored = false
	mechanism.last.clear()
	mechanism.phase = 1.0
	mechanism.shift_locked = state.get("shift_locked", false)
	mechanism.shift_requested = mechanism.shift_locked
	mechanism.shift_position = float(state.get("shift_position", mechanism.shift_locked and mechanism.powered))
	mechanism.shift_motion = 0
	mechanism.express = false
	mechanism.tab_clear_held = false
	mechanism.keyboard_locked = mechanism.is_locked_at(mechanism.position, mechanism.right_margin, mechanism.margin_released)
	mechanism.message = ""
	finished_pages.assign(document.finished_pages)
	return true

static func decode_page(encoded: String) -> Image:
	var png := Marshalls.base64_to_raw(encoded)
	if not valid_page_png(png):
		return null
	var page := Image.new()
	return page if page.load_png_from_buffer(png) == OK and not page.is_empty() else null

static func read_document(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var document: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not document is Dictionary or document.get("version") != VERSION or document.get("machine_id") != "serena":
		return {}
	if not document.get("finished_pages") is Array or not document.get("state") is Dictionary:
		return {}
	return document if valid_state(document.state) else {}

static func valid_state(state: Dictionary) -> bool:
	if state.has("paper_flex_state") and not PaperFlex.valid_state(state.paper_flex_state):
		return false
	var edge: Variant = state.get("paper_edge_guide", 0.0)
	if not finite_number(edge) or absf(edge) > Cycle.MAX_PAPER_OFFSET:
		return false
	if not valid_detent(state.get("copy_setting", 0), 0, 4) or not valid_detent(state.get("impression_setting", 3), 1, 5):
		return false
	if not valid_registration(state):
		return false
	var left: Variant = state.get("bail_left_x", REGISTRATION_DEFAULTS.bail_left_x)
	var right: Variant = state.get("bail_right_x", REGISTRATION_DEFAULTS.bail_right_x)
	if not finite_number(left) or not finite_number(right) or left < -Cycle.BAIL_LIMIT or right > Cycle.BAIL_LIMIT or right - left < Cycle.BAIL_SEPARATION - 0.000001:
		return false
	if not state.get("shift_locked", false) is bool:
		return false
	var shift: Variant = state.get("shift_position", 0.0)
	if not finite_number(shift) or shift < 0.0 or shift > 1.0:
		return false
	for field in FLAGS:
		if not state.get(field) is bool:
			return false
	for field in FLOAT_FIELDS + INTEGER_FIELDS:
		if not finite_number(state.get(field)):
			return false
	for field in INTEGER_FIELDS:
		if state[field] != floorf(state[field]):
			return false
	if int(state.pitch) not in [10, 12] or state.line_spacing not in [1.0, 1.5, 2.0]:
		return false
	if state.has("media_inventory") and not MediaInventory.valid_state(state.media_inventory,int(state.print_count),int(state.correction_feed)): return false
	if state.has("media"):
		var media = state.media
		if not media is Dictionary or not Service.valid_media_state(media.get("service")) or not MediaGrab.valid_snapshot(media.get("slack")): return false
		var service = media.service
		for kind in media.slack:
			var parts := ["cassette"] if kind=="ribbon" else ["supply","takeup"]
			for id in parts:
				if id in service.get("removed",[]): return false
			if service.get("threaded",{}).get(kind,5)!=5: return false
	if state.line < 0.0 or state.line > Cycle.MAX_LINE:
		return false
	if state.print_count < 0 or state.print_count >= 9_007_199_254_740_992 or state.correction_feed < 0 or state.correction_feed > state.print_count:
		return false
	if not valid_position(state.position) or not valid_position(state.left_margin) or not valid_position(state.right_margin):
		return false
	if state.left_margin >= state.right_margin or not state.get("tab_stops") is Array or not state.get("impressions") is Array:
		return false
	var previous_stop := Cycle.MIN_POSITION - 1
	for stop in state.tab_stops:
		if not valid_position(stop) or stop <= previous_stop:
			return false
		if state.get("tab_rack", "") == "universal" and int(stop) % 10 != 0:
			return false
		previous_stop = int(stop)
	for mark in state.impressions:
		if not mark is Dictionary or not valid_registration(mark) or not valid_position(mark.get("position")):
			return false
		if not MediaInventory.valid_mark(mark,int(state.print_count),int(state.correction_feed)): return false
		var top = mark.get("media_top",0.0)
		var bottom = mark.get("media_bottom",1.0)
		if not finite_number(top) or not finite_number(bottom) or top < 0. or bottom > 1. or top > bottom: return false
		for field in ["grip_dx", "grip_feed"]:
			var shift_cm: Variant = mark.get(field, 0.0)
			if not finite_number(shift_cm) or absf(shift_cm) > Cycle.MAX_PAPER_GRIP_SHIFT:
				return false
		if not finite_number(mark.get("line")) or mark.line < 0.0 or mark.line > Cycle.MAX_LINE:
			return false
		if not valid_detent(mark.get("impression_setting", 3), 1, 5):
			return false
		if not mark.get("face") is String or mark.face.is_empty() or mark.get("kind", "strike") not in ["strike", "lift"]:
			return false
	return true

static func valid_registration(source: Dictionary) -> bool:
	var offset: Variant = source.get("paper_offset", 0.0)
	var skew: Variant = source.get("paper_skew", 0.0)
	return finite_number(offset) and absf(offset) <= Cycle.MAX_PAPER_OFFSET and finite_number(skew) and absf(skew) <= Cycle.MAX_PAPER_SKEW

static func valid_detent(value: Variant, low: int, high: int) -> bool:
	return finite_number(value) and floorf(value) == value and value >= low and value <= high

static func finite_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and is_finite(value)

static func valid_position(value: Variant) -> bool:
	return finite_number(value) and value == floorf(value) and value >= Cycle.MIN_POSITION and value <= Cycle.MAX_POSITION

static func valid_page_png(bytes: PackedByteArray) -> bool:
	# The PNG signature and IHDR precede the raster. Header dimensions are big-endian.
	if bytes.size() < 33 or bytes.slice(0, 16) != PackedByteArray([
		137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82,
	]):
		return false
	var width := (bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19]
	var height := (bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23]
	return valid_page_size(width, height)

static func valid_page_size(width: int, height: int) -> bool:
	return width > 0 and height > 0 and width <= MAX_PAGE_DIMENSION and height <= MAX_PAGE_DIMENSION and width * height <= MAX_PAGE_PIXELS

static func write_with_backup(path: String, contents: String, preserve_backup := false) -> bool:
	var target := ProjectSettings.globalize_path(path)
	var pending := target + ".tmp"
	var backup := target + ".bak"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(contents)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(pending)
		return false
	# Stage the previous primary, then publish the replacement before rotating
	# the recovery copy. An interruption leaves a primary or recovery file.
	var backup_pending := backup + ".tmp"
	var has_primary := not preserve_backup and FileAccess.file_exists(target)
	if has_primary and DirAccess.copy_absolute(target, backup_pending) != OK:
		DirAccess.remove_absolute(backup_pending)
		DirAccess.remove_absolute(pending)
		return false
	if DirAccess.rename_absolute(pending, target) != OK:
		DirAccess.remove_absolute(pending)
		if has_primary:
			DirAccess.remove_absolute(backup_pending)
		return false
	if has_primary and DirAccess.rename_absolute(backup_pending, backup) != OK:
		DirAccess.remove_absolute(backup_pending)
	return true
