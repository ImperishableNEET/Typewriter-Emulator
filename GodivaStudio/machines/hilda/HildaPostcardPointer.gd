extends RefCounted

var mesh: Mesh
var vertices := PackedVector3Array()
var indices := PackedInt32Array()
var uvs := PackedVector2Array()
var grip := Vector2.ZERO
var depth := 0.

func hit(sheet: MeshInstance3D, origin: Vector3, direction: Vector3) -> Dictionary:
	if not sheet.mesh: return {}
	var inverse := sheet.global_transform.affine_inverse()
	var local_origin := inverse*origin
	var local_direction := inverse.basis*direction
	if sheet.get_aabb().intersects_ray(local_origin,local_direction) == null: return {}
	if mesh != sheet.mesh:
		mesh = sheet.mesh
		var surface := mesh.surface_get_arrays(0)
		vertices = surface[Mesh.ARRAY_VERTEX]
		uvs = surface[Mesh.ARRAY_TEX_UV]
		indices = surface[Mesh.ARRAY_INDEX]
	var nearest := INF
	var picked := {}
	for i in range(0,indices.size(),3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var contact = Geometry3D.ray_intersects_triangle(local_origin,local_direction,vertices[a],vertices[b],vertices[c])
		if contact == null: continue
		var distance := local_origin.distance_squared_to(contact)
		if distance >= nearest: continue
		nearest = distance
		var weights := Geometry3D.get_triangle_barycentric_coords(contact,vertices[a],vertices[b],vertices[c])
		picked = {"point":sheet.to_global(contact), "uv":uvs[a]*weights.x+uvs[b]*weights.y+uvs[c]*weights.z}
	return picked

func arm(camera: Camera3D, picked: Dictionary):
	grip = picked.uv
	depth = -camera.to_local(picked.point).z

func pull(camera: Camera3D, start: Vector2, end: Vector2) -> Vector3:
	var offset := camera.project_position(end,depth)-camera.project_position(start,depth)
	var bias := offset.length()*.35+offset.dot(camera.global_basis.y)*.65
	return offset-preload("res://machines/ReadingLens.gd").screen_ray(camera,start)*bias
