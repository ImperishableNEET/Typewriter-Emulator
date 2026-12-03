extends RefCounted
## IBM Selectric service manual, keyboard section, printed pp. 20–21
## (PDF pp. 22–23), figs. 2–7. The upper interposer lug separates the
## compensator balls. The flat rear latch retains the depressed blade until
## the two-sided filter shaft drives it forward and clear.
## Section opening, ball pitch, spring shape, shaft flank profile and
## contact angles are illustrative, scaled to the imported selector bank.
## Coordinates are in its parent frame: +Z forward, +Y upward, X across.

const BALL_Y := 4.95
const BALL_Z := 5.08
var root: Node3D
var shaft: Node3D
var balls: Array[Node3D] = []
var ball_centers: Array[float] = []
var springs: Dictionary = {}
var lane_x: Dictionary = {}

func setup(view, trains) -> void:
	var frame: Node3D = view.parts.SelectorInterposer.get_parent()
	root = trains.joint(frame, "KeyboardStorageSection", Vector3.ZERO)
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color("#c28f50")
	bronze.metallic = 0.62
	bronze.roughness = 0.31
	var lanes: Array[float] = []
	for key in trains.trains:
		var train: Dictionary = trains.trains[key]
		var blade: Node3D = train.interposer
		var x := blade.position.x
		lanes.append(x)
		lane_x[key] = x
		# Hook rises from the blade and projects rearward over the ball row.
		var lug_z := BALL_Z - blade.position.z
		trains.box(blade, "CompensatorLugStem", Vector3(0, 0.55, lug_z + 0.30), Vector3(0.13, 0.80, 0.15), bronze)
		trains.box(blade, "CompensatorLugArm", Vector3(0, 0.91, lug_z + 0.15), Vector3(0.13, 0.13, 0.42), bronze)
		trains.box(blade, "CompensatorLugTip", Vector3(0, 0.79, lug_z), Vector3(0.13, 0.25, 0.15), bronze)
		var spring: Node3D = trains.joint(root, "LatchSpring" + str(train.root.name), Vector3(x, 5.55, 3.80))
		trains.beam(spring, "Leaf", Vector3.ZERO, Vector3(0, -1.27, 0.20), 0.14, 0.08, bronze)
		trains.beam(spring, "Lip", Vector3(0, -1.27, 0.20), Vector3(0, -1.27, 0.47), 0.14, 0.08, bronze)
		springs[key] = spring
	lanes.sort()
	var pitch := lanes[1] - lanes[0]
	var span: float = lanes.back() - lanes.front() + 2.0 * pitch
	var diameter := pitch * 0.97
	var sphere := SphereMesh.new()
	sphere.radius = diameter / 2.0
	sphere.height = diameter
	sphere.radial_segments = 16
	sphere.rings = 8
	for i in range(lanes.size() + 1):
		var x := lanes[0] + pitch * (i - 0.5)
		var ball: Node3D = trains.surface(root, "SteelBall%02d" % i, sphere, trains.steel)
		ball.position = Vector3(x, BALL_Y, BALL_Z)
		balls.append(ball)
		ball_centers.append(x)
	# Back and bottom of the tube remain in section so the balls stay visible.
	view.parts["StorageCompensator"] = trains.box(root, "TubeBack", Vector3(0, BALL_Y, BALL_Z - diameter * 0.53), Vector3(span, diameter, 0.07), trains.blued)
	trains.box(root, "TubeFloor", Vector3(0, BALL_Y - diameter * 0.53, BALL_Z), Vector3(span, 0.07, diameter), trains.blued)
	for side in [-1, 1]:
		trains.box(root, "EndPlug" + str(side), Vector3(side * (span * 0.5 + 0.10), BALL_Y, BALL_Z), Vector3(0.14, diameter, diameter), bronze)
	trains.box(root, "SpringGuide", Vector3(0, 5.56, 3.80), Vector3(span, 0.13, 0.18), trains.blued)
	shaft = trains.joint(root, "FilterShaft", Vector3(0, 4.02, 3.87))
	view.parts["StorageFilterShaft"] = shaft
	var axle := CylinderMesh.new()
	axle.top_radius = 0.13
	axle.bottom_radius = 0.13
	axle.height = span
	var spindle: Node3D = trains.surface(shaft, "Spindle", axle, trains.steel)
	spindle.rotation.z = PI / 2
	for side in [-1, 1]:
		trains.box(shaft, "WorkingFlank" + str(side), Vector3(0, side * 0.23, 0), Vector3(span, 0.45, 0.17), trains.blued)
	root.hide()

func update(shown: Array, state: Dictionary) -> void:
	root.visible = not shown.is_empty()
	if not root.visible:
		return
	var occupant := str(state.get("occupant", ""))
	var seated := lane_x.has(occupant)
	var depth := clampf(float(state.get("stored_depth", 1.0)), 0.0, 1.0) if seated else 0.0
	var x := float(lane_x.get(occupant, 0.0))
	for i in balls.size():
		var shift := signf(ball_centers[i] - x) * 0.085 * depth
		balls[i].position.x = ball_centers[i] + shift
	for key in springs:
		var spring: Node3D = springs[key]
		spring.visible = key in shown
		spring.rotation.x = deg_to_rad(-6.0 * depth) if key == occupant else 0.0
	shaft.rotation.x = deg_to_rad(float(state.get("shaft", 0.0)))
