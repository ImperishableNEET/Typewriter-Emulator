extends RefCounted
## Material accounting separate from the page, in the same feed steps as the drives.
const MEDIA := ["ribbon", "tape"]
# Pitch at the modeled film driver and the tape ratchet, in cm per cycle.
const RIBBON_STEP_CM := TAU * 2.625 * .32 / 18.
const TAPE_STEP_CM := TAU * .29 / 12.
const STEP_CM := {"ribbon": RIBBON_STEP_CM, "tape": TAPE_STEP_CM}
# Starting loads for the simulated supply packs. These are estimates, not
# measured lengths for the owner's cassette or correction spool.
const CAPACITY_CM := {"ribbon": 5000., "tape": 500.}
const JSON_SAFE_INTEGER := 9_007_199_254_740_991

var entries := {
	"ribbon": {"origin_step": 0, "feed_step": 0, "used": [[], [], []], "starting_fill_known": true},
	"tape": {"origin_step": 0, "feed_step": 0, "used": [[]], "starting_fill_known": true},
}

func material_step(medium: String) -> int:
	var entry: Dictionary = entries[medium]
	return int(entry.feed_step) - int(entry.origin_step)

func material_limit(medium: String) -> float:
	if not entries[medium].starting_fill_known:
		return INF
	return float(CAPACITY_CM[medium]) / float(STEP_CM[medium])

func available_at(medium: String, step_fraction := 0.0) -> bool:
	return material_step(medium) + step_fraction < material_limit(medium)

func record_contact(medium: String, track: int):
	var entry: Dictionary = entries[medium]
	var steps: Array = entry.used[track]
	var step: int = entry.feed_step
	var stride: int = entry.used.size()
	if not steps.is_empty() and int(steps.back()[1]) + stride == step:
		steps.back()[1] = step
	else:
		steps.append([step, step])

func was_contacted(medium: String, step: int, track: int) -> bool:
	var used: Array = entries[medium].used
	if track < 0 or track >= used.size():
		return false
	if step < 0 or step % used.size() != track:
		return false
	for run in used[track]:
		if step < int(run[0]):
			return false
		if step <= int(run[1]):
			return true
	return false

func last_contact(medium: String) -> Dictionary:
	var entry: Dictionary = entries[medium]
	var latest := int(entry.origin_step) - 1
	var step := latest
	var last_track := -1
	for track in entry.used.size():
		var runs: Array = entry.used[track]
		if runs.is_empty():
			continue
		var candidate := int(runs.back()[1])
		if candidate > step:
			step = candidate
			last_track = track
	return {} if step == latest else {
		"step": step,
		"track": last_track,
		"distance_cm": (step - int(entry.origin_step)) * float(STEP_CM[medium]),
	}

func advance(print_count: int, correction_feed: int):
	entries.ribbon.feed_step = print_count
	entries.tape.feed_step = correction_feed

func replace(medium: String):
	var entry: Dictionary = entries[medium]
	entry.origin_step = entry.feed_step
	entry.starting_fill_known = true

func quantities(medium: String) -> Dictionary:
	var entry: Dictionary = entries[medium]
	var advance_cm := float(material_step(medium)) * float(STEP_CM[medium])
	var capacity_cm: float = CAPACITY_CM[medium]
	var track_count: int = entry.used.size()
	var contacts := 0
	for track in track_count:
		var first_on_track := int(entry.origin_step) + posmod(track - int(entry.origin_step), track_count)
		for run in entry.used[track]:
			var start := maxi(first_on_track, int(run[0]))
			if start <= int(run[1]):
				contacts += 1 + floori(float(int(run[1]) - start) / track_count)
	return {
		"advanced_cm": advance_cm,
		"takeup_cm": minf(advance_cm, capacity_cm) if entry.starting_fill_known else null,
		"remaining_cm": maxf(0., capacity_cm - advance_cm) if entry.starting_fill_known else null,
		"capacity_cm": capacity_cm,
		"contacts": contacts,
	}

func describe() -> String:
	var lines: PackedStringArray = []
	for medium in MEDIA:
		var amounts := quantities(medium)
		var label := "Film ribbon" if medium == "ribbon" else "Lift-off tape"
		if amounts.remaining_cm == null:
			lines.append("%s · %s advanced · original fill unknown" % [label, length_label(amounts.advanced_cm)])
		else:
			lines.append("%s · est. %s supply · %s take-up" %
				[label, length_label(amounts.remaining_cm), length_label(amounts.takeup_cm)])
	return "\n".join(lines)

func length_label(cm: float) -> String:
	return "%.1f cm" % cm if cm < 100.0 else "%.2f m" % (cm / 100.0)

func snapshot() -> Dictionary:
	return entries.duplicate(true)

func restore(state: Dictionary, print_count: int, correction_feed: int):
	if not state.is_empty() and valid_state(state, print_count, correction_feed):
		entries = state.duplicate(true)
		for entry in entries.values():
			entry.origin_step = int(entry.origin_step)
			entry.feed_step = int(entry.feed_step)
			for runs in entry.used:
				for run in runs:
					run[0] = int(run[0])
					run[1] = int(run[1])
		return
	# A legacy draft records completed drive cycles, but has no initial fill
	# or contact history. Keep the feed addresses and leave those amounts unknown.
	entries = {
		"ribbon": {"origin_step": 0, "feed_step": print_count, "used": [[], [], []], "starting_fill_known": false},
		"tape": {"origin_step": 0, "feed_step": correction_feed, "used": [[]], "starting_fill_known": false},
	}

static func valid_state(state: Variant, print_count: int, correction_feed: int) -> bool:
	if not state is Dictionary or state.size() != MEDIA.size():
		return false
	for medium in MEDIA:
		var entry: Variant = state.get(medium)
		var feed := print_count if medium == "ribbon" else correction_feed
		if not entry is Dictionary or not entry.get("starting_fill_known") is bool:
			return false
		if not whole_number(entry.get("feed_step"), feed, feed) or not whole_number(entry.get("origin_step"), 0, feed):
			return false
		if not valid_runs(entry.get("used"), 3 if medium == "ribbon" else 1, feed):
			return false
		if not entry.starting_fill_known and int(entry.origin_step) != 0:
			return false
	return true

static func valid_runs(used: Variant, track_count: int, feed: int) -> bool:
	if not used is Array or used.size() != track_count:
		return false
	for track in track_count:
		if not used[track] is Array:
			return false
		var previous_end := -track_count - 1
		for run in used[track]:
			if not run is Array or run.size() != 2:
				return false
			if not whole_number(run[0], previous_end + track_count + 1, feed - 1):
				return false
			if not whole_number(run[1], int(run[0]), feed - 1):
				return false
			if int(run[0]) % track_count != track or int(run[1]) % track_count != track:
				return false
			previous_end = int(run[1])
	return true

static func valid_mark(mark: Dictionary, print_count: int, correction_feed: int) -> bool:
	if not mark.has("media_step") and not mark.has("media_track"):
		return true
	var tape: bool = mark.get("kind", "strike") == "lift"
	var step: Variant = mark.get("media_step")
	var track: Variant = mark.get("media_track")
	if not whole_number(step, 0, (correction_feed if tape else print_count) - 1):
		return false
	var expected_track := 0 if tape else int(step) % 3
	return whole_number(track, expected_track, expected_track)

static func whole_number(value: Variant, low: int, high: int) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and value == floorf(value) \
		and value >= low and value <= mini(high, JSON_SAFE_INTEGER)
