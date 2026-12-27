extends SceneTree
## Inspect the imported mechanism in an isolated desk, including between sheet vertices.
var errors := 0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	if not ok:
		if errors < 4: push_error(message)
		errors += 1

func run():
	if OS.get_environment("HILDA_QA") != "isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	var rig = current_scene.machine
	rig.set_process(false)
	var lever = rig.control_meshes["Return"][0]
	check(lever.get_active_material(0) == rig.return_arm.get_active_material(0),"Lever finish differs")
	var wheel = rig.pivots.HildaEscapeWheel
	var rocker = rig.pivots.HildaRocker
	check(rig.pivots.HildaHoldingDog.get_parent()==rocker and rig.pivots.HildaReceivingDog.get_parent()==rocker,"Dogs must ride the rocker")
	var shape := PackedVector2Array()
	for i in 20:
		for pt in [[0,.102],[.32,.123],[.56,.123],[.95,.102]]:
			var a: float = TAU*(i+pt[0])/20.
			shape.append(Vector2(sin(a),cos(a))*pt[1]*1000.)
	for part in ["26 Loose dog","28 Fixed pallet"]:
		var mesh = rig.model.find_child(part,true,false)
		# Normal, late, fast/light and slow/heavy transfers.
		for setup in [[0.,1.,1.,1.],[.21,1.,1.,1.],[.24,1.5,.75,1.25],[.15,.65,1.25,.75]]:
			for i in 501:
				var pose = rig.Transfer.sample(i*.002,1.,setup[0],setup[1],setup[2],0.,setup[3])
				rig._pose_dogs(pose.release,pose.receive,pose.reset)
				rig._place_column(pose.travel,0.,pose)
				var tx: Transform3D = wheel.global_transform.affine_inverse()*mesh.global_transform
				var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				for vertex in vertices:
					var q: Vector3 = tx*vertex
					if q.z > .0445 and q.z < .0755 and Vector2(q.x,q.y).length() <= .123 and Geometry2D.is_point_in_polygon(Vector2(q.x,q.y)*1000.,shape):
						check(false,part+" inside tooth at sample "+str([i,setup]))
						break
				var spring = rig.pivots.HildaDogSpring
				check(spring.to_global(Vector3(.062,0,0)).distance_to(rig.pivots.HildaHoldingDog.to_global(Vector3(.006,.020,.026))) < .00001,"Spring missed dog stud")
				check(rig.pivots.HildaRockerSpring.transform.basis.x.length()*.029 > .009,"Compression coils bottomed")
	var writer = current_scene.writer
	for stock in ["Letter","Postcard"]:
		writer.reset(stock)
		for half in [0,7,12,22,45,80]:
			for lift in [0.,.15,.25,.35,.45,.5,.6,.7,.8,.9,1.]:
				writer.data.half = half
				writer.data.bail_lift = lift
				rig.sync()
				var faces: PackedVector3Array = rig.sheet.mesh.get_faces()
				var center: Vector2 = rig.postcard_flex.roller_center
				var closest := INF
				for i in range(0,faces.size(),3):
					var a := faces[i]
					var b := faces[i+2]
					var start := Vector2(a.y,a.z)
					var end := Vector2(b.y,b.z)
					var near := Geometry2D.get_closest_point_to_segment(center,start,end)
					closest = minf(closest,center.distance_to(near))
					for point in [start,end,start.lerp(end,.25),start.lerp(end,.5),start.lerp(end,.75)]:
						if point.y >= 1.32 and point.y <= 1.404 and point.x < -1.294 and point.x > -1.414:
							check(false,"Paper enters rider envelope at "+str(point))
				check(closest >= .04999,"Sheet through roller "+str([stock,half,lift,closest]))
				if lift == 0. and half == 22: check(closest < .052,"Bail misses paper")
	if not errors: print("HILDA_FIT_OK")
	quit(int(errors>0))
