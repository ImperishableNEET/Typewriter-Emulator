extends RefCounted
## Closed dies from the cleaned specimen. Keep ink transfer independent.
## One complete 52-row optical cell must fit inside the .026 shift.
const UNIT := .026/52.
const HEIGHT := .0009
const CONTACT := Vector3(0.,1.12,-.9104)

static func quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3):
	tool.set_normal((c-a).cross(b-a).normalized())
	for point in [a,b,c,a,c,d]: tool.add_vertex(point)

static var relief: Image = preload("res://machines/hilda/relief.png").get_image()

static func cast_sort(image: Image, cutoff: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := Vector3.BACK*HEIGHT
	for y in 52:
		for x in 32:
			if image.get_pixel(x,y).a < cutoff: continue
			var a := Vector3(x-16,26-y,0)*UNIT
			var b := a+Vector3.DOWN*UNIT
			var c := b+Vector3.RIGHT*UNIT
			var d := a+Vector3.RIGHT*UNIT
			quad(tool,a,b,c,d)
			quad(tool,d+step,c+step,b+step,a+step)
			if x==0 or image.get_pixel(x-1,y).a < cutoff: quad(tool,b,a,a+step,b+step)
			if y==51 or image.get_pixel(x,y+1).a < cutoff: quad(tool,c,b,b+step,c+step)
			if x==31 or image.get_pixel(x+1,y).a < cutoff: quad(tool,d,c,c+step,d+step)
			if y==0 or image.get_pixel(x,y-1).a < cutoff: quad(tool,a,d,d+step,a+step)
	tool.index()
	return tool.commit()

static func fit(bar: Node3D, faces: Array, writer, metal: Material):
	var strike := bar.transform.rotated_local(Vector3.RIGHT,-2.54)
	for surface: MeshInstance3D in bar.find_children("*","MeshInstance3D",true,false):
		var label := str(surface.name)
		if label.contains("typeface"):
			var upper := int(label.ends_with("026"))
			var glyph: String = faces[upper]
			var origin: Array = writer.meta.chars[glyph]
			surface.mesh = cast_sort(relief.get_region(Rect2i(origin[0],origin[1],32,52)),.5)
			surface.material_override = metal
			surface.transform = strike.affine_inverse()*Transform3D(Basis.IDENTITY,CONTACT+Vector3.UP*.026*upper)
			surface.set_meta("sort",glyph)
		elif label.ends_with("Slug"):
			# Remove import quantization at the joint with the cast lettering.
			var xf := strike*surface.transform
			var front := INF
			for v in surface.mesh.get_faces():
				front = minf(front,(xf*v).z)
			surface.position += strike.basis.inverse()*Vector3.BACK*(CONTACT.z+HEIGHT-front)
		elif label.ends_with("hammer blade"):
			# Recess the soldered end behind the face in printing coordinates.
			var xf := strike*surface.transform
			var arrays := surface.mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i in points.size():
				var v := xf*points[i]
				if v.z < -.906:
					v.z = -.906
					points[i] = xf.affine_inverse()*v
			arrays[Mesh.ARRAY_VERTEX] = points
			var blade := ArrayMesh.new()
			blade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			blade.surface_set_material(0,surface.mesh.surface_get_material(0))
			surface.mesh = blade
