extends RefCounted
## Quiet handling sounds are approximations. Paper recordings, when present,
## take precedence for inserting and withdrawing the sheet.
const Sound := preload("res://machines/serena/SerenaSound.gd")
const Service := preload("res://machines/serena/SerenaService.gd")
const Cabinet := preload("res://machines/serena/SerenaCabinetPose.gd")
const CONTROLS := {
	"bail_open": ["PaperBail", "latch"], "paper_released": ["PaperRelease", "detent"],
	"platen_detent_released": ["LineFinder", "detent"], "platen_variable": ["VariableKnob", "detent"],
	"pitch": ["PitchSelector", "detent"], "line_spacing": ["LineSpacingSelector", "detent"],
	"copy_setting": ["CopyControlLever", "detent"], "impression_setting": ["ImpressionLever", "detent"],
	"bail_left_x": ["BailRollerLeft", "slide"], "bail_right_x": ["BailRollerRight", "slide"],
	"paper_edge_guide": ["PaperEdgeGuide", "slide"], "left_margin": ["LeftMarginStop", "latch"],
	"right_margin": ["RightMarginStop", "latch"],
}
# Resonance, decay, noise fraction and relative level for each material.
const MATERIALS := {
	"detent": [1450, 0.0035, 0.43, 0.17], "latch": [890, 0.008, 0.48, 0.22],
	"panel": [185, 0.024, 0.55, 0.32], "plastic": [660, 0.008, 0.64, 0.18],
	"slide": [510, 0.020, 0.96, 0.095], "paper": [1450, 0.035, 0.98, 0.19],
	"metal": [1190, 0.011, 0.32, 0.19],
}
var audio
var machine
var previous := {}
var last_take := {}
var rng := RandomNumberGenerator.new()

func setup(player, mechanism) -> void:
	audio = player
	machine = mechanism
	rng.randomize()
	for family: String in MATERIALS:
		var spec: Array = MATERIALS[family]
		for i in 3:
			var partial := 0.91 + 0.09 * i
			var hits := [[0.0, spec[0] * partial, spec[1], spec[2], 0.75],
				[0.004 + i * 0.002, spec[0] * 0.56, spec[1] * 0.75, spec[2], 0.30]]
			audio.samples["handling_%s_%d" % [family, i]] = Sound.impact(hits)
	remember()
	machine.changed.connect(changed)

func remember() -> void:
	for field: String in CONTROLS:
		previous[field] = machine.get(field)
	for field in ["paper_loaded", "paper_offset", "paper_skew", "line", "platen_turn"]:
		previous[field] = machine.get(field)

func play(family: String, part: String, gain := 1.0) -> void:
	var take := (int(last_take.get(family, rng.randi_range(0, 2))) + rng.randi_range(1, 2)) % 3
	last_take[family] = take
	var origin: Vector3 = audio.part_location(part, Vector3.ZERO)
	audio.one_shot("handling_%s_%d" % [family, take], origin, MATERIALS[family][3] * gain)

func changed() -> void:
	for field: String in CONTROLS:
		if machine.get(field) != previous[field]:
			play(CONTROLS[field][1], CONTROLS[field][0])
	if machine.paper_loaded != previous.paper_loaded:
		var tag := "paper_in" if machine.paper_loaded else "paper_out"
		if audio.samples.has(tag):
			audio.one_shot(tag, audio.part_location("PlatenFeed", Vector3.ZERO), 0.29)
		else:
			play("paper", "PlatenFeed")
	elif machine.platen_turn != previous.platen_turn and machine.message == "Platen turned":
		play("slide" if machine.platen_variable or machine.platen_detent_released else "detent", "IndexRatchet")
	elif machine.message == "Sheet repositioned" and (machine.paper_offset != previous.paper_offset or machine.paper_skew != previous.paper_skew or machine.line != previous.line):
		play("paper", "PlatenFeed", 0.55)
	remember()

func service_action(id: String, seated: bool) -> void:
	var gain := 1.0 if seated else 0.7
	if id == "cover":
		play("panel", "Cover", gain)
	elif Service.PARTS.has(id):
		var family := "metal"
		if id in ["case", "bottom", "grille", "platen"]: family = "panel"
		elif id in ["cassette", "element", "supply", "takeup"]: family = "plastic"
		elif id in ["front_roll", "rear_roll", "tilt_tape", "rotate_tape"]: family = "slide"
		play(family, Service.PARTS[id].node, gain)
	elif Cabinet.HINGES.has(id):
		play("panel" if id in ["paper_table", "chassis_tilt"] else "latch", Cabinet.HINGES[id][0], gain)
	elif id == "rotate_spring":
		play("metal", "SpringGrip", gain)
