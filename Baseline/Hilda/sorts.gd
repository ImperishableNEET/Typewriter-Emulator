extends SceneTree
const Sorts = preload("res://machines/hilda/HildaSorts.gd")
var failures := 0
func _initialize(): call_deferred("run")

func check(ok: bool, message: String):
	if not ok:
		failures += 1
		if failures < 5: push_error(message)

func run():
	if OS.get_environment("HILDA_QA") != "isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	var rig = current_scene.machine
	var writer = current_scene.writer
	var heads := []
	for label in writer.meta.bars:
		var bar = rig.pivots[rig.actions[label][2]]
		heads.append(bar.find_child("*typeface*000",true,false))
	var minimum := INF
	for i in heads.size():
		var label = writer.meta.bars.keys()[i]
		for tick in 33:
			var t := tick/32.
			rig._pose(label,t,t,"Black")
			var a: Transform3D = heads[i].global_transform
			var center := Vector3(0,.013,.0194)
			for j in heads.size():
				if i==j: continue
				var b: Transform3D = heads[j].global_transform
				var delta := a*center-b*center
				if delta.length_squared()>.007: continue
				var best := -INF
				var half := Vector3(.021,.029,.0185)
				for axis in [a.basis.x,a.basis.y,a.basis.z,b.basis.x,b.basis.y,b.basis.z]:
					var u: Vector3 = axis.normalized()
					best=maxf(best,absf(delta.dot(u))-half.dot((a.basis.transposed()*u).abs()+(b.basis.transposed()*u).abs()))
				minimum=minf(minimum,best)
	check(minimum>0.,"Slug envelopes overlap")
	var count := 0
	for label in writer.meta.bars:
		var bar = rig.pivots[rig.actions[label][2]]
		var pair: Array = writer.machine_profile.keyboard.faces_for(label)
		for side in 2:
			rig._shift(bool(side),1.)
			rig._pose(label,1.,1.,"Black")
			var glyph: String = pair[side]
			var die = bar.find_child("*typeface*"+("026" if side else "000"),true,false)
			if die == null:
				check(false,"Missing die "+glyph)
				continue
			check(die.get_meta("sort") == glyph,"Wrong face "+glyph)
			var tx: Transform3D = rig.model.global_transform.affine_inverse()*die.global_transform
			var triangles: PackedVector3Array = die.mesh.get_faces()
			var slug = bar.find_child("*Slug",true,false)
			var front := INF
			for v in slug.mesh.get_faces():
				front = minf(front,rig.model.to_local(slug.to_global(v)).z)
			check(absf(front-Sorts.CONTACT.z-Sorts.HEIGHT)<.00002,"Detached backing "+glyph+" "+str(front))
			var printed := {}
			for i in range(0,triangles.size(),3):
				if triangles[i].z+triangles[i+1].z+triangles[i+2].z > .00001: continue
				var center := tx*((triangles[i]+triangles[i+1]+triangles[i+2])/3.)
				check(absf(center.z-Sorts.CONTACT.z)<.00002,"Strike depth "+glyph)
				var pt := (center-Sorts.CONTACT)/Sorts.UNIT
				printed[Vector2i(floori(pt.x+16.),floori(26.-pt.y))] = true
			var start: Array = writer.meta.chars[glyph]
			var image: Image = Sorts.relief.get_region(Rect2i(start[0],start[1],32,52))
			check(not printed.is_empty(),"No relief "+glyph)
			for y in 52:
				for x in 32:
					check(printed.has(Vector2i(x,y)) == (image.get_pixel(x,y).a>=.5),"Imprint mismatch "+glyph)
			var blade = bar.find_child("*hammer blade",true,false)
			for vertex in blade.mesh.get_faces():
				check(rig.model.to_local(blade.to_global(vertex)).z>-.909,"Blade pierced face "+glyph)
			count += 1
	check(count==88,"Expected 88 faces")
	if failures==0: print("HILDA_SORTS_OK ",count)
	quit(int(failures>0))
