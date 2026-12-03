extends SceneTree
## Run with --headless --path GodivaStudio --script res://machines/serena/SerenaMediaInventoryChecks.gd.
const Cycle := preload("res://machines/serena/SelectricCycle.gd")
const Inventory := preload("res://machines/serena/SerenaMediaInventory.gd")
const Session := preload("res://machines/serena/SerenaSession.gd")
var failures := 0

func _initialize():
	call_deferred("run")

func check(condition: bool, detail: String):
	if condition:
		return
	failures += 1
	push_error(detail)

func strike(machine: Cycle, key: String):
	check(machine.strike(key), "Serena accepted " + key)
	machine.tick(1.0)

func run():
	var machine := Cycle.new()
	machine.position = 0
	machine.set_power(true)
	strike(machine, "a")
	strike(machine, Cycle.CORRECT_KEY)
	strike(machine, "a")
	check(machine.impressions[0].media_step == 0 and machine.impressions[0].media_track == 0,
		"a strike addresses the ribbon's current step and lift track")
	check(machine.impressions[1].media_step == 0 and machine.impressions[1].media_track == 0 and machine.impressions[1].kind == "lift",
		"the correcting strike addresses the current tape instead")
	check(machine.media_inventory.material_step("ribbon") == 2 and machine.media_inventory.material_step("tape") == 1,
		"both drives feed on correction but Correct alone uses neither")
	check(machine.media_inventory.quantities("ribbon").contacts == 1 and machine.media_inventory.quantities("tape").contacts == 1,
		"feed usage and material contacts are distinct")
	var before := machine.media_inventory.snapshot()
	machine.pose(machine.last, .58)
	machine.pose(machine.last, .95)
	check(before == machine.media_inventory.snapshot(), "replay and scrubbing cannot spend additional supply")

	machine.paper_loaded = false
	machine.bail_open = true
	check(machine.load_sheet(true), "fresh stock loads")
	strike(machine, "b")
	check(machine.impressions[0].media_step == 2 and machine.impressions[0].media_track == 2,
		"a fresh sheet does not rewind the ribbon")
	check(machine.media_inventory.was_contacted("ribbon", 0, 0)
		and not machine.media_inventory.was_contacted("ribbon", 1, 1)
		and machine.media_inventory.was_contacted("tape", 0, 0),
		"the historical run ledger keeps used addresses and their feed-only gaps after paper replacement")
	check(machine.media_inventory.last_contact("ribbon").step == 2
		and machine.media_inventory.last_contact("ribbon").track == 2,
		"the inventory identifies the most recently used track and address")
	var ribbon := machine.media_inventory.quantities("ribbon")
	check(is_equal_approx(ribbon.takeup_cm, 3. * Inventory.RIBBON_STEP_CM)
		and is_equal_approx(ribbon.takeup_cm + ribbon.remaining_cm, ribbon.capacity_cm),
		"estimated supply and take-up balance the ribbon load")

	var pages: Array[String] = []
	var path := "user://serena-media-inventory-%s.serena" % Time.get_ticks_usec()
	var legacy_path := path + ".legacy"
	check(Session.save_file(path, machine, pages), "the inventory draft saves")
	var reopened := Cycle.new()
	check(Session.load_file(path, reopened, pages), "the inventory draft reopens")
	check(reopened.media_inventory.snapshot() == machine.media_inventory.snapshot()
		and reopened.impressions == machine.impressions, "round trip preserves inventory and material addresses")
	var document := Session.read_document(path)
	document.state.erase("media_inventory")
	for mark in document.state.impressions:
		mark.erase("media_step")
		mark.erase("media_track")
	var file := FileAccess.open(legacy_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(document))
	file.close()
	check(Session.load_file(legacy_path, reopened, pages), "pre-inventory drafts still load")
	var legacy := reopened.media_inventory.quantities("ribbon")
	check(legacy.remaining_cm == null and legacy.takeup_cm == null
		and is_equal_approx(legacy.advanced_cm, 3. * Inventory.RIBBON_STEP_CM),
		"legacy migration preserves recorded travel without inventing a starting fill")
	check(reopened.replace_medium("ribbon") and reopened.media_inventory.material_step("ribbon") == 0
		and reopened.media_inventory.material_step("tape") == 1,
		"explicit replacement replenishes only the new medium")
	strike(reopened, "c")
	check(reopened.impressions.back().media_step == 3 and reopened.media_inventory.material_step("ribbon") == 1,
		"replacement starts a fresh local stock position and preserves unique historical addresses")
	check(machine.replace_medium("ribbon") and machine.media_inventory.was_contacted("ribbon", 0, 0)
		and machine.media_inventory.quantities("ribbon").contacts == 0
		and machine.media_inventory.last_contact("ribbon").is_empty(),
		"replacement replenishes the current pack without losing old used addresses")

	var invalid := reopened.media_inventory.snapshot()
	invalid.ribbon.feed_step = 1.5
	check(not Inventory.valid_state(invalid, reopened.print_count, reopened.correction_feed),
		"inventory rejects a fractional or inconsistent feed index")
	check(not Inventory.valid_mark({"media_step": 0, "media_track": 1, "kind": "lift"}, 1, 1),
		"correction tape rejects a film-only track")
	invalid = reopened.media_inventory.snapshot()
	invalid.ribbon.used[0] = [[2, 2]]
	check(not Inventory.valid_state(invalid, reopened.print_count, reopened.correction_feed),
		"a used run must belong to its physical film track")

	var empty := Cycle.new()
	empty.position = 0
	empty.print_count = ceili(empty.media_inventory.material_limit("ribbon"))
	empty.media_inventory.advance(empty.print_count, 0)
	empty.set_power(true)
	strike(empty, "a")
	check(empty.impressions[0].media_top == 0.0 and empty.impressions[0].media_bottom == 0.0
		and empty.media_inventory.quantities("ribbon").remaining_cm == 0.0
		and not empty.media_inventory.was_contacted("ribbon", empty.print_count - 1, (empty.print_count - 1) % 3),
		"the drive can cycle past empty while an exhausted modeled ribbon transfers no ink")
	check(empty.pose({}, 1.0).ribbon_material_step == empty.media_inventory.material_limit("ribbon"),
		"physical material travel stops at the estimated end of the ribbon")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(legacy_path))
	if failures == 0:
		print("SERENA_MEDIA_INVENTORY_TEST_OK")
	quit(0 if failures == 0 else 1)
