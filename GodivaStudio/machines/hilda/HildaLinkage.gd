extends RefCounted
## Keep the two draw wires seated between independently moving pivots.
## Solve the rocker and key angles from their fixed-length draw wires.
var wires: Dictionary = {}

func setup(model: Node3D, actions: Dictionary) -> void:
	var parts := {}
	for node in model.find_children("Hilda*", "Node3D", true, false):
		parts[node.name] = node
	for label in actions:
		var prefix := str(actions[label][0]).trim_suffix("Key")
		var pairs: Array = []
		for suffix in [["KeyWire","KeyPin","InputPin"], ["BarWire","OutputPin","TailPin"]]:
			var rod: Node3D = parts.get(prefix + suffix[0])
			var start: Node3D = parts.get(prefix + suffix[1])
			var end: Node3D = parts.get(prefix + suffix[2])
			if rod and start and end:
				pairs.append([rod, start, end, start.global_position.distance_to(end.global_position)])
		if not pairs.is_empty():
			wires[label] = pairs
			pose(label)

# Intersection of a pin orbit about local X with a sphere about the far pin.
# The assembly branch through the rest angle is continuous over the stroke.
func _close_joint(pin: Node3D, far_pin: Node3D, length: float, home: Transform3D) -> void:
	var joint := pin.get_parent() as Node3D
	var base := (joint.get_parent() as Node3D).global_transform * home
	var far := base.affine_inverse() * far_pin.global_position
	var arm := pin.position
	var cosine := far.y * arm.y + far.z * arm.z
	var sine := far.z * arm.y - far.y * arm.z
	var radius := Vector2(cosine, sine).length()
	if radius < 0.000001:
		return
	var product := (far.length_squared() + arm.length_squared() - length * length) * 0.5 - far.x * arm.x
	var phase := atan2(sine, cosine)
	var opening := acos(clampf(product / radius, -1.0, 1.0))
	var first := wrapf(phase - opening, -PI, PI)
	var second := wrapf(phase + opening, -PI, PI)
	joint.transform = home.rotated_local(Vector3.RIGHT, first if absf(first) < absf(second) else second)

func close_train(label: String, homes: Dictionary) -> void:
	var rods: Array = wires.get(label, [])
	if rods.size() != 2:
		return
	var output: Array = rods[1]
	var input: Array = rods[0]
	_close_joint(output[1], output[2], output[3], homes[output[1].get_parent().name])
	_close_joint(input[1], input[2], input[3], homes[input[1].get_parent().name])
	pose(label)

func pose(label: String) -> void:
	for assembly in wires.get(label, []):
		var wire: Node3D = assembly[0]
		var start: Vector3 = assembly[1].global_position
		var span: Vector3 = assembly[2].global_position - start
		var direction := span.normalized()
		if direction.is_zero_approx(): continue
		var up := Vector3.RIGHT if absf(direction.y) > 0.97 else Vector3.UP
		var basis := Basis.looking_at(direction, up)
		basis.z *= float(assembly[3])
		wire.global_transform = Transform3D(basis, start)

func sync_basket(homes: Dictionary) -> void:
	# A Shift stroke moves the tail pin on every bar, even between strikes.
	for label in wires:
		close_train(label, homes)
