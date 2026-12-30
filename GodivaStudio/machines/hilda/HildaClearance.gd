extends RefCounted
## Signed face margin of the pallet surface against each extruded tooth.
## Units are local mesh units. A positive margin expands the face planes,
## a negative one insets them. At corners this differs from Euclidean distance.
const COUNT := 20
const EPS := 0.000001
var ring_indices := PackedInt32Array()
var tooth := -1
var margin := INF

# Recover the four ordered stations per tooth from one end of the imported
# extrusion. Topology stays fixed as HildaRig bends the two tip stations.
func bind(mesh: Mesh) -> bool:
	ring_indices.clear()
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var order := {}
	for i in vertices.size():
		var point := vertices[i]
		if point.z < mesh.get_aabb().end.z - EPS: continue
		var angle := fposmod(atan2(point.x,point.y)+.01,TAU)
		order[angle] = i
	if order.size() != COUNT*4: return false
	var angles := order.keys()
	angles.sort()
	for angle in angles: ring_indices.append(order[angle])
	return true

static func planes_for(points: PackedVector3Array, lower: float, upper: float) -> Array[Plane]:
	var planes: Array[Plane] = [Plane(Vector3.BACK,upper),Plane(Vector3.FORWARD,-lower)]
	for i in 4:
		var edge := points[(i+1)%4]-points[i]
		var normal := Vector3(-edge.y,edge.x,0.).normalized()
		planes.append(Plane(normal,points[i]))
	return planes

# Clip the triangle to the intersection of the six half spaces. Also catches
# a face crossing the tooth with all three vertices outside the tooth.
static func intersects(poly: PackedVector3Array, planes: Array[Plane], offset: float) -> bool:
	for plane in planes:
		var output := PackedVector3Array()
		var a := poly[-1]
		var da := plane.distance_to(a)-offset
		for b in poly:
			var db := plane.distance_to(b)-offset
			if (da <= 0.) != (db <= 0.):
				output.append(a.lerp(b,da/(da-db)))
			if db <= 0.: output.append(b)
			a = b
			da = db
		if output.is_empty(): return false
		poly = output
	return true

func measure(star: MeshInstance3D, dog: MeshInstance3D) -> Dictionary:
	if ring_indices.is_empty() and not bind(star.mesh):
		push_error("Unrecognized starwheel extrusion")
		return {}
	var vertices: PackedVector3Array = star.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var box := star.mesh.get_aabb()
	var transform := star.global_transform.affine_inverse()*dog.global_transform
	var data := dog.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = transform*data[Mesh.ARRAY_VERTEX]
	var surface := PackedVector3Array()
	if data[Mesh.ARRAY_INDEX] == null:
		surface = verts
	else:
		for i in data[Mesh.ARRAY_INDEX]: surface.append(verts[i])
	var bounds := transform*dog.mesh.get_aabb()
	var center := bounds.get_center()
	var radius := bounds.size*.5
	margin = INF
	tooth = -1
	var nearest := floori(atan2(center.x,center.y)*COUNT/TAU)
	for step in COUNT:
		var index := posmod(nearest + (step+1)/2*(1 if step%2 else -1),COUNT)
		var points := PackedVector3Array()
		for j in 4: points.append(vertices[ring_indices[4*index+j]])
		var planes := planes_for(points,box.position.z,box.end.z)
		var skip := false
		for plane in planes:
			if plane.distance_to(center)-plane.normal.abs().dot(radius) >= margin:
				skip = true
				break
		if skip: continue
		scan_faces(surface,planes,index)
	return {"tooth":tooth,"margin":margin}

func scan_faces(surface: PackedVector3Array, planes: Array[Plane], index: int):
	for i in range(0,surface.size(),3):
		var a := surface[i]
		var b := surface[i+1]
		var c := surface[i+2]
		var low := -INF
		var high := -INF
		for plane in planes:
			var da := plane.distance_to(a)
			low = maxf(low,minf(da,minf(plane.distance_to(b),plane.distance_to(c))))
			if low >= margin: break
			high = maxf(high,da)
		if low >= margin: continue
		var triangle := PackedVector3Array([a,b,c])
		if high >= margin:
			if not intersects(triangle,planes,margin): continue
			high = margin
		while high-low > EPS:
			var mid := (low+high)*.5
			if intersects(triangle,planes,mid): high = mid
			else: low = mid
		if high < margin:
			margin = high
			tooth = index
