extends SceneTree
## Run with --headless --path GodivaStudio --script res://machines/serena/SerenaGripInkChecks.gd.
const Ink = preload("res://machines/serena/SerenaInk.gd")
const Cycle = preload("res://machines/serena/SelectricCycle.gd")
const Session = preload("res://machines/serena/SerenaSession.gd")
const PaperFlex = preload("res://machines/serena/SerenaPaperFlex.gd")
var failures := 0
var grip := Vector2.ZERO
var sampled_positions: Array[int] = []

func _initialize():
	call_deferred("run")

func check(condition: bool, message: String):
	if condition:
		return
	failures += 1
	push_error(message)

func contact(position: int) -> Vector2:
	sampled_positions.append(position)
	return grip

func cycles() -> Cycle:
	var machine := Cycle.new()
	machine.position = 0
	machine.paper_grip_at_contact = contact
	return machine

func print_and_lift(strike_shift: Vector2, tape_shift: Vector2) -> Cycle:
	var machine := cycles()
	machine.set_power(true)
	grip = Vector2.ZERO
	check(machine.strike("a"), "Serena accepts the print key")
	grip = strike_shift
	machine.tick(1.0)
	check(machine.strike(Cycle.CORRECT_KEY), "Serena accepts Correct and backspaces")
	machine.tick(1.0)
	check(machine.strike("a"), "Serena accepts the correction key's matching face")
	grip = tape_shift
	machine.tick(1.0)
	check(machine.impressions.size() == 2 and machine.impressions[1].kind == "lift",
		"the machine records a correction event after the original strike")
	return machine

func alpha_count(image: Image) -> int:
	var count := 0
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.0:
				count += 1
	return count

func run():
	var mask := Image.create(Ink.CELL.x, Ink.CELL.y, false, Image.FORMAT_RGBA8)
	mask.fill_rect(Rect2i(12, 25, 8, 10), Color.BLACK)
	var atlas := ImageTexture.create_from_image(mask)
	var glyphs := {"a": [0, 0, Ink.CELL.x, Ink.CELL.y]}
	var ink := Ink.new()
	var shifted := Vector2(3.0, 2.0) / Ink.PIXELS_PER_CM
	var tape_machine := cycles()
	tape_machine.medium_at_contact = func(kind: String): return Vector2(0.,30./52.) if kind == "tape" else Vector2(0.,1.)
	tape_machine.set_power(true)
	for key in ["a",Cycle.CORRECT_KEY,"a"]:
		tape_machine.strike(key)
		tape_machine.tick(1.0)
	ink.update(tape_machine.impressions, atlas, glyphs, 36.0)
	check(alpha_count(ink.texture.get_image()) == 40,"Half-height tape at contact leaves the lower half of the ink")
	var matched := print_and_lift(shifted, shifted)
	check(Ink.contact(matched.impressions[0]).is_equal_approx(Vector2(-3.0, 2.0)),
		"print placement samples the displaced sheet at contact")
	ink.update(matched.impressions, atlas, glyphs, 36.0)
	check(alpha_count(ink.texture.get_image()) == 0, "matched correction lifts all overlapping ink")
	for mark in matched.impressions:
		mark.paper_skew = 0.03
		mark.paper_offset = 0.15
	check(Ink.contact(matched.impressions[0]).is_equal_approx(
		Vector2(-3.0 - 0.15 * Ink.PIXELS_PER_CM, 2.0).rotated(-0.03)),
		"the existing paper offset and grip shift both precede the inverse skew")
	ink.update(matched.impressions, atlas, glyphs, 36.0)
	check(alpha_count(ink.texture.get_image()) == 0, "matching footprints still cancel on a skewed sheet")

	var partial := print_and_lift(shifted, shifted + Vector2(4.0, 0.0) / Ink.PIXELS_PER_CM)
	ink.update(partial.impressions, atlas, glyphs, 36.0)
	check(alpha_count(ink.texture.get_image()) == 40, "partial correction lifts exactly half the test footprint")
	var data_before_save := ink.texture.get_image().get_data()
	var path := "user://serena-grip-ink-%s.serena" % Time.get_ticks_usec()
	var pages: Array[String] = []
	var reopened := Cycle.new()
	var lanes := []
	lanes.resize(2 * (PaperFlex.LANES + 1))
	lanes.fill(.025)
	partial.paper_flex_state = {"grip": [0.5, 3.0], "pull": [0.05, 0.5, 0.9], "slip": lanes, "pinned": true}
	check(Session.save_file(path, partial, pages) and Session.load_file(path, reopened, pages),
		"draft reload preserves displaced ribbon and correction events")
	check(reopened.paper_flex_state == partial.paper_flex_state, "draft reload preserves the settled slip and pinned bend")
	ink.update(reopened.impressions, atlas, glyphs, 36.0)
	check(ink.texture.get_image().get_data() == data_before_save, "reloaded correction reproduces the same partial ink")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	reopened.paper_loaded = false
	reopened.bail_open = true
	check(reopened.load_sheet(true) and reopened.paper_flex_state.is_empty() and reopened.impressions.is_empty(),
		"blank stock starts with an unbent grip state and no previous ink")

	var missed := print_and_lift(shifted, shifted + Vector2(0.0, 11.0) / Ink.PIXELS_PER_CM)
	ink.update(missed.impressions, atlas, glyphs, 36.0)
	check(alpha_count(ink.texture.get_image()) == 80, "a missed correction leaves the original ink intact")
	var no_grip := print_and_lift(Vector2.ZERO, Vector2.ZERO)
	check(not no_grip.impressions[0].has("grip_dx"), "ordinary typing keeps the existing mark format")
	ink.update(no_grip.impressions, atlas, glyphs, 36.0)
	check(alpha_count(ink.texture.get_image()) == 0, "unshifted strike and correction still match")
	var subpixel := Vector2(0.35, 0.0) / Ink.PIXELS_PER_CM
	var slight := print_and_lift(Vector2.ZERO, subpixel)
	ink.update(slight.impressions, atlas, glyphs, 36.0)
	check(alpha_count(ink.texture.get_image()) == 10, "a 0.35 pixel correction shift leaves one partially inked edge")
	var aligned_subpixel := print_and_lift(subpixel, subpixel)
	ink.update(aligned_subpixel.impressions, atlas, glyphs, 36.0)
	check(alpha_count(ink.texture.get_image()) == 0, "fractional print and lift coverage still cancel exactly")

	sampled_positions.clear()
	var queued := cycles()
	queued.set_power(true)
	check(queued.strike("a"), "the first print cycle engages")
	queued.advance_cycle(queued.timing("storage_open") + .01)
	check(queued.strike("b"), "the next print key queues")
	queued.tick(1.0)
	check(sampled_positions == [0, queued.column_step()], "two queued strikes sample their own carrier positions")
	sampled_positions.clear()
	var manual := cycles()
	check(manual.engage_key("a", true) and manual.turn_by_hand(180.0), "the hand-driven cycle strikes")
	check(sampled_positions == [0], "hand-driven contact samples the registration once")
	check_postcard(atlas, glyphs)
	if failures == 0:
		print("SERENA_GRIP_INK_TEST_OK")
	quit(0 if failures == 0 else 1)

func check_postcard(atlas: Texture2D, glyphs: Dictionary):
	for pitch in [10, 12]:
		var machine := Cycle.new()
		machine.postcard = true
		machine.pitch = pitch
		machine.position = -360 - machine.column_step()
		machine.set_power(true)
		machine.strike("a")
		machine.tick(1.0)
		check(machine.impressions.is_empty() and machine.position == -360 and
			machine.media_inventory.was_contacted("ribbon", 0, 0),
			"bare platen consumes ribbon and advances at %d pitch" % pitch)
		machine.strike("a")
		machine.tick(1.0)
		var ink := Ink.new()
		ink.update(machine.impressions, atlas, glyphs, 36.0, {}, true)
		check(ink.texture != null and alpha_count(ink.texture.get_image()) == 40,
			"the left edge clips half of the ribbon mask at %d pitch" % pitch)
		machine.strike(Cycle.CORRECT_KEY)
		machine.tick(1.0)
		machine.strike("a")
		machine.tick(1.0)
		ink.update(machine.impressions, atlas, glyphs, 36.0, {}, true)
		check(ink.texture != null and alpha_count(ink.texture.get_image()) == 0,
			"lift-off clears only the portion of the glyph on the card")
		machine.position = 360
		machine.strike("a")
		machine.tick(1.0)
		ink.update(machine.impressions, atlas, glyphs, 36.0, {}, true)
		check(ink.texture != null and alpha_count(ink.texture.get_image()) == 40,
			"the right edge clips the other half of the glyph")

		machine.position = 300
		machine.line = 5.0
		machine.paper_skew = 0.05
		machine.paper_offset = -1.5
		machine.strike("a")
		machine.tick(1.0)
		check(machine.impressions.size() == 3, "skew and offset can move a nominally inside column to the bare platen")
		machine.paper_offset = 1.5
		machine.strike("a")
		machine.tick(1.0)
		check(machine.impressions.size() == 4, "moving the card underneath the same area restores print")
		machine.strike(Cycle.CORRECT_KEY)
		machine.tick(1.0)
		machine.strike("a")
		machine.paper_offset = -1.5
		machine.tick(1.0)
		check(machine.impressions.size() == 4 and not machine.last.paper_contact and
			machine.media_inventory.was_contacted("tape", 1, 0),
			"moving the card clear before contact leaves the ink in place and still uses correction tape")
