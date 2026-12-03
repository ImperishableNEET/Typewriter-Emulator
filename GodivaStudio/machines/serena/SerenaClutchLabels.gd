extends "res://machines/MechanismLabels.gd"
## Callouts stay on their pivots while the operator orbits the clutch cutaway.

const CALLOUTS := [
	["PrintKey_40", "M key", Vector2(-42, -32)],
	["ClutchLockoutGrip", "Lockout bail", Vector2(-72, -38)],
	["CycleClutchLatch", "Cycle clutch latch", Vector2(12, -47)],
	["HandCycleWheel", "Handwheel", Vector2(12, 38)],
]
var inspection := 11
var overview_captions: Array = []
const RETURN_CALLOUTS := [
	["ReturnDrum", "Cord drum", Vector2(16, -42)],
	["LeftMarginStop", "Left margin stop", Vector2(-35, -44)],
	["ReturnPulleyRear", "Corner pulley", Vector2(-52, 32)],
	["IndexPawl", "Index pawl", Vector2(-40, -36)],
]
const RETURN_CLUTCH_CALLOUTS := [
	["ReturnShoe", "Return shoe arm", Vector2(-110, -55)],
	["ReturnPinion", "Drive pinion", Vector2(-110, 30)],
	["ReturnKeeper", "Latch keeper", Vector2(25, 48)],
]
const FEED_CALLOUTS := [
	["PlatenFeed", "Platen", Vector2(100, -40)],
	["PaperDeflector", "Paper deflector", Vector2(-146, 48)],
	["FeedRollFront", "Front feed roll", Vector2(-154, -38)],
	["FeedRollRear", "Rear feed roll", Vector2(95, -45)],
	["CorrectingCardholder", "Correcting cardholder", Vector2(46, 46)],
]

func show_paper_feed(away: Dictionary) -> void:
	var count := 1
	if away.has("platen"):
		count = 2
	if away.has("deflector"):
		count = 4
	if away.has("front_roll") and away.has("rear_roll"):
		count = 5
	if captions.size() != count:
		captions = FEED_CALLOUTS.slice(0, count)

func captions_for_view() -> Array:
	match inspection:
		4: return [["TiltTerminal", "Tilt tape terminal", Vector2(-139, -30)],
			["RotateTerminal", "Rotate tape terminal", Vector2(53, -40)],
			["SpringGrip", "Rotate spring", Vector2(16, 56)]]
		13: return RETURN_CALLOUTS
		14: return RETURN_CLUTCH_CALLOUTS
		15: return [["ReturnEscapementPawl", "Escapement pawl", Vector2(30, -48)]]
		16: return captions
		17: return overview_captions
		18: return [["DetentTiltTip", "Tilt detent", Vector2(-110, -28)],
			["DetentRotateTip", "Rotate detent", Vector2(35, -34)],
			["DetentCam", "Detent cam", Vector2(32, 32)]]
		19: return [["RibbonLiftArm", "Film lift", Vector2(-95, -38)],
			["TapeLiftArm", "Tape lift", Vector2(40, -32)],
			["RibbonFeedWheel", "Film feed wheel", Vector2(35, 30)],
			["TapeFeedPawl", "Tape feed pawl", Vector2(-112, 38)]]
		20: return [["BackspaceDriverTooth", "Driver tooth", Vector2(34, -48)],
			["BackspaceRatchet", "Drum ratchet", Vector2(-115, -22)],
			["BackspacePitchCam", "Pitch cam", Vector2(32, 35)]]
	return CALLOUTS
