extends RefCounted
## Rotations around the modeled hinge axes. The same angles project the
## operator's clicked surface to its actual end position during a drag.
const HINGES := {
	"paper_table": ["PaperTable", -60.0],
	"case_left_release": ["CaseLeftRelease", 42.0],
	"case_right_release": ["CaseRightRelease", 42.0],
	"margin_left_lift": ["LeftMarginLift", -80.0],
	"margin_right_lift": ["RightMarginLift", -80.0],
	"pointer_lift": ["PointerLift", -86.0],
	"bottom_release": ["BottomRelease", 48.0],
	"chassis_tilt": ["ChassisTilt", -40.0],
}
const GRILLE_TRAVEL := Vector3(0, 10.5, 0)

static func apply(view, hand: Dictionary) -> void:
	for id in HINGES:
		var setting := float(hand.get(id, view.service.amount.get(id, 0.0)))
		view.rotate_part(HINGES[id][0], Vector3.RIGHT, setting * float(HINGES[id][1]))
	var grille := float(hand.get("grille", view.service.amount.get("grille", 0.0)))
	view.service_displacement("VentGrille", GRILLE_TRAVEL * grille)

static func grab_end(view, id: String, point: Vector3, away_at_start: bool) -> Vector3:
	var direction := -1.0 if away_at_start else 1.0
	if id == "grille":
		return point + GRILLE_TRAVEL * direction
	var hinge: Node3D = view.parts.get(HINGES[id][0])
	var axis := hinge.global_basis.x.normalized()
	var sweep := deg_to_rad(float(HINGES[id][1]) * direction)
	return hinge.global_position + (point - hinge.global_position).rotated(axis, sweep)
