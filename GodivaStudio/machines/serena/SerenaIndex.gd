extends Control
## Operator looking down, with the platen at twelve. Positive selector
## rotation is counterclockwise (IBM service manual p. 52, figure 8).
var readings := PackedFloat64Array()

static func degrees(teeth: float) -> float:
	return fposmod(-teeth*360./22.,360.)

static func clock_text(teeth: float) -> String:
	var minutes := roundi(degrees(teeth)*2.)%720
	return "%d:%02d" % [((minutes/60+11)%12)+1,minutes%60]

static func mark(element: Node3D):
	# The cap rim remains fixed to the type element when the latch opens.
	var m := ImmediateMesh.new()
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color("#fff6df")
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	var corners := [Vector3(0,1.382,-.813),Vector3(.109,1.382,-.61),Vector3(-.109,1.382,-.61)]
	var center := Vector3(0,1.382,-.678)
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES,ink)
	for i in 3:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i+1)%3]
		var u := a.lerp(center,.34)
		var v := b.lerp(center,.34)
		for pt in [a,b,v,a,v,u]: m.surface_add_vertex(pt)
	m.surface_end()
	var marker := MeshInstance3D.new()
	marker.mesh = m
	marker.name = "ElementIndexTriangle"
	element.add_child(marker)

func _init():
	custom_minimum_size = Vector2(460,135)
	tooltip_text = "Operator view. The gold tick is the reported 2 o’clock direction. The gap between the two lowercase readings shows continued spring recovery."

func _draw():
	if readings.size()!=3: return
	var font := get_theme_default_font()
	for i in 3:
		var width := size.x/3.
		var x := width*i
		var c := Vector2(x+width*.5,65.)
		var pen := Color("#beeadc")
		draw_string(font,Vector2(x,16),["T · Shift held","t · cycle end","t · after wait"][i],HORIZONTAL_ALIGNMENT_CENTER,width,14)
		draw_circle(c,39.,Color("#17272c"))
		for tick in 12:
			var ray := Vector2.UP.rotated(tick*TAU/12.)
			draw_line(c+ray*32.,c+ray*38.,Color("#ffbc62") if tick==2 else Color("#92a8ac"),3. if tick==2 else 1.,true)
		var ray := Vector2.UP.rotated(deg_to_rad(degrees(readings[i])))
		var side := ray.orthogonal()*6.
		draw_colored_polygon(PackedVector2Array([c+ray*31.,c+ray*19.+side,c+ray*19.-side]),pen)
		draw_line(c,c+ray*22.,pen,2.,true)
		draw_string(font,Vector2(x,124),"%s   %.1f°" % [clock_text(readings[i]),degrees(readings[i])],HORIZONTAL_ALIGNMENT_CENTER,width,14,pen)
