extends RefCounted

# A faded transverse belt mark follows the surface of the existing closed belt.
# The model uses equal pulley pitch radii and two straight common tangents.
const PITCH_RADIUS := 1.08
const OUTSIDE_RADIUS := 1.21
var mark: MeshInstance3D
var run := Vector3.ZERO
var span := 0.0
var radial := Vector3.ZERO

func setup(parts: Dictionary):
	if not parts.has_all(["DriveBelt", "ClutchPulley", "MotorPulley"]):
		return
	var belt: Node3D = parts.DriveBelt
	run = belt.to_local(parts.MotorPulley.global_position) - belt.to_local(parts.ClutchPulley.global_position)
	span = run.length()
	run = run.normalized()
	radial = run.cross(Vector3.RIGHT)
	var box := BoxMesh.new()
	box.size = Vector3(0.42, 0.018, 0.085)
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color("#8b8676")
	ink.roughness = 0.91
	box.material = ink
	mark = MeshInstance3D.new()
	mark.mesh = box
	mark.name = "Belt travel mark"
	belt.add_child(mark)
	set_travel(0.0)

func set_travel(degrees: float):
	if span <= 0.0:
		return
	var arc := PI * PITCH_RADIUS
	var distance := fposmod(deg_to_rad(degrees) * PITCH_RADIUS, 2.0 * (span + arc))
	var normal := radial
	var center := Vector3.ZERO
	if distance < span:
		center = run * distance
	elif distance < span + arc:
		center = run * span
		normal = radial.rotated(Vector3.RIGHT, (distance - span) / PITCH_RADIUS)
	elif distance < span * 2.0 + arc:
		normal = -radial
		center = run * (2.0 * span + arc - distance)
	else:
		normal = (-radial).rotated(Vector3.RIGHT, (distance - 2.0 * span - arc) / PITCH_RADIUS)
	mark.transform = Transform3D(Basis(Vector3.RIGHT, normal, Vector3.RIGHT.cross(normal)),
		center + normal * OUTSIDE_RADIUS)
