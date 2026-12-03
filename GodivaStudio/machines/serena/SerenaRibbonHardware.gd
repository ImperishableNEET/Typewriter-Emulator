extends RefCounted

# IBM Selectric Service Manual, printed pp. 200–203 and 212–215.
# The cam stack runs on the imported print shaft. The lower, eighteen-window
# wheel advances the film-mode gear train on the carrier, under the cartridge.
const LAYERS := 1 | (1 << 5) | (1 << 9)
var carrier: Node3D
var steel := StandardMaterial3D.new()
var dark := StandardMaterial3D.new()
var brass := StandardMaterial3D.new()
var film_pack := StandardMaterial3D.new()
var parts := {}
var gears: Array = []
var rods: Array = []
var lift_cam: Node3D
var roller: Node3D
var film_surfaces := {}
var film_packs := {}
const FILM_SUPPLY_RADIUS := 1.53
const FILM_TAKEUP_RADIUS := 1.13
const Inventory := preload("res://machines/serena/SerenaMediaInventory.gd")
var timing: Dictionary

func setup(view):
	carrier = view.parts.get("Carrier")
	if not carrier or not view.parts.has_all(["RibbonWindHub", "TapeFeedSwing", "RibbonLift", "CorrectionLift"]):
		return
	timing = JSON.parse_string(FileAccess.get_file_as_string("res://machines/serena/selection.json")).timing
	for pair in [[steel,"#a9b2b1"], [dark,"#5a6875"], [brass,"#ae9560"]]:
		pair[0].albedo_color = Color(pair[1])
		pair[0].metallic = 0.63
		pair[0].roughness = 0.35
		pair[0].cull_mode = BaseMaterial3D.CULL_DISABLED
	for id in ["RibbonLift", "CorrectionLift", "CorrectionSupply", "CorrectionTakeup",
			"RibbonWindHub", "TapeFeedSwing", "TapeGuideRelease", "TapeSeparator", "TypeElement"]:
		view.include_in_inspection(view.parts.get(id), 10)
	film_pack.albedo_color = Color("#302c2c")
	film_pack.roughness = .40
	# Keep the cassette shell out of the isolated layer so the gears can be
	# followed through to its winding hub. Parts on the carrier stay seated.
	# Narrow mounting sections expose the shaft and the underside of the
	# ribbon plate in section without filling the working paths of the pawls.
	cylinder(carrier,Vector3(-1.69,10.62,-3.17),Vector3(1.64,10.62,-3.17),.192,steel)
	cylinder(carrier,Vector3(2.75,10.62,-3.17),Vector3(3.23,10.62,-3.17),.192,steel)
	link(carrier,Vector3(-2.03,11.08,-4.03),Vector3(2.03,11.08,-4.03),.20,dark)
	for side in [-1,1]:
		link(carrier,Vector3(side*1.97,11.08,-4.03),Vector3(side*1.97,11.24,-4.05),.19,steel)
		link(carrier,Vector3(side*1.97,11.08,-4.03),Vector3(side*2.91,10.12,-2.15),.19,dark)
		link(carrier,Vector3(side*2.91,10.12,-2.15),Vector3(side*3.51,10.12,-.57),.18,dark)
	link(carrier,Vector3(2.96,10.13,-2.11),Vector3(3.16,10.14,-1.68),.32,steel)
	lift_cam = anchor(view, "RibbonLiftCam", carrier, Vector3(0.54,10.62,-3.17))
	for track in 3:
		cam_lobe(lift_cam, 0.16 * track, 0.31 - 0.07 * track, "lift")
	var feed_cam := anchor(view, "RibbonFeedCam", carrier, Vector3(1.43,10.62,-3.17))
	cam_lobe(feed_cam, 0.0, 0.25, "feed")
	var tape_cam := anchor(view, "TapeLiftCam", carrier, Vector3(-1.49,10.62,-3.17))
	cam_lobe(tape_cam, 0.0, 0.33, "lift")
	var tape_feed_cam := anchor(view,"TapeFeedCam",carrier,Vector3(3.05,10.62,-3.17))
	cam_lobe(tape_feed_cam, 0, 0.23, "tape")
	var follower := anchor(view,"RibbonLiftFollower",carrier,Vector3(0.54,11.08,-3.90))
	roller = anchor(view,"RibbonLiftRoller",follower,Vector3(0,0.02,0.68))
	cylinder(roller,Vector3.LEFT*.09,Vector3.RIGHT*.09,.13,brass)
	link(follower,Vector3.ZERO,Vector3(0,.02,.68),.10,steel)
	var arm := anchor(view,"RibbonLiftArm",carrier,Vector3(0,11.23,-4.05))
	cylinder(arm,Vector3.LEFT*1.99,Vector3.RIGHT*1.99,.085,dark)
	for side in [-1.0,1.0]:
		var base := Vector3(1.97*float(side),0,0)
		var end := base + Vector3(0,.06,-1.30)
		link(arm,base,end,.12,steel)
		flexible_link(arm,end,view.parts.RibbonLift,Vector3(2.02*float(side),-1.31,.67),.065)
	var tape_arm := anchor(view,"TapeLiftArm",carrier,Vector3(-1.49,11.0,-4.06))
	link(tape_arm,Vector3.ZERO,Vector3(0,.08,.87),.12,steel)
	cylinder(tape_arm,Vector3(-.12,.08,.87),Vector3(.12,.08,.87),.12,brass)
	link(tape_arm,Vector3.ZERO,Vector3(-.78,.12,-1.36),.13,dark)
	flexible_link(tape_arm,Vector3(-.78,.12,-1.36),view.parts.CorrectionLift,Vector3(-2.33,-1.05,.77),.085)

	var wheel := anchor(view,"RibbonFeedWheel",carrier,Vector3(3.03,10.00,-1.90))
	window_wheel(wheel,18,.69)
	cylinder(wheel,Vector3.DOWN*.15,Vector3.UP*1.02,.12,steel)
	var pawl := anchor(view,"RibbonFeedPawl",carrier,Vector3(1.43,10.97,-3.69))
	link(pawl,Vector3.ZERO,Vector3(0,-.10,.51),.13,steel)
	cylinder(pawl,Vector3(-.10,-.10,.51),Vector3(.10,-.10,.51),.10,brass)
	link(pawl,Vector3.ZERO,Vector3(.83,-.87,1.75),.10,steel)
	link(pawl,Vector3(.83,-.87,1.75),Vector3(1.08,-.96,1.75),.075,brass)
	var detent := Vector3(3.92,10.02,-2.58)
	link(carrier,detent,Vector3(3.48,10.02,-2.36),.065,brass)
	# Film mode meshes the large feed gear with the small first pinion.
	var centers := [Vector3(3.03,10.61,-1.90),Vector3(3.52,10.61,-1.86),
		Vector3(3.94,10.76,-1.58),Vector3(4.12,10.76,-1.15)]
	for i in centers.size():
		var id: String = ["RibbonFeedGear","RibbonFirstGear","RibbonSecondGear","RibbonDriver"][i]
		var gear := anchor(view,id,carrier,centers[i])
		gears.append(gear)
		var radius: float = [.35,.15,.24,.23][i]
		gear_disk(gear,radius,[18,8,12,12][i],0,steel if i % 2 == 0 else brass)
		if i == 1:
			gear_disk(gear,.28,14,.15,steel)
		if i == 3:
			cylinder(gear,Vector3.ZERO,Vector3.UP*.70,.11,dark)
			gear_disk(gear,.32,12,.64,dark)
		if i > 0:
			link(carrier,centers[i-1]+Vector3.DOWN*.19,centers[i]+Vector3.DOWN*.19,.16,dark)
	# Both packs leave with the cassette. Its shock wire indexes the
	# supply core while the carrier-mounted spiked driver pulls the take-up.
	var cassette: Node3D = view.parts.RibbonCassette
	for side in [-1, 1]:
		var core := anchor(view, "RibbonSupplyCore" if side < 0 else "RibbonTakeupCore",
			cassette,Vector3(side*2.74,0,.04))
		var radius := FILM_SUPPLY_RADIUS if side < 0 else FILM_TAKEUP_RADIUS
		film_packs[side] = cylinder(core,Vector3.DOWN*.24,Vector3.UP*.24,radius,film_pack)
		gear_disk(core,radius*.91,30,.27,dark)
		cylinder(core,Vector3.UP*.27,Vector3.UP*.57,.33,brass)
		for tooth in 3:
			var spoke := Vector3.RIGHT.rotated(Vector3.UP,TAU*tooth/3)
			link(core,spoke*.34+Vector3.UP*.38,spoke*radius*.80+Vector3.UP*.38,.066,steel)
	var spring_hook := Vector3(-4.25,.32,-1.69)
	link(cassette,spring_hook,Vector3(-4.47,.32,-.74),.048,steel)
	link(cassette,Vector3(-4.47,.32,-.74),Vector3(-4.07,.32,-.36),.048,steel)
	var selector := anchor(view,"RibbonLiftControl",carrier,Vector3(1.35,10.45,-2.48))
	link(selector,Vector3.ZERO,Vector3(1.29,-.37,.55),.075,brass)
	link(selector,Vector3.ZERO,Vector3(-.77,.63,-.74),.075,brass)
	var tape_swing: Node3D = view.parts.TapeFeedSwing
	var driver := anchor(view,"TapeDriver",tape_swing,Vector3(.97,.48,-.16))
	for child in tape_swing.get_children():
		if child is MeshInstance3D and str(child.name).begins_with("Tape feed spike"):
			child.reparent(driver, true)
	window_wheel(driver,12,.29,-.24)
	var tape_pawl := anchor(view,"TapeFeedPawl",tape_swing,Vector3(.02,.19,-.52))
	link(tape_pawl,Vector3.ZERO,Vector3(.93,.02,.13),.085,steel)
	link(tape_pawl,Vector3(.93,.02,.13),Vector3(.93,.08,.18),.055,brass)
	var bell := anchor(view,"TapeFeedBellcrank",carrier,Vector3(3.05,11.16,-3.26))
	link(bell,Vector3.ZERO,Vector3(.30,.12,-.41),.10,steel)
	flexible_link(bell,Vector3(.30,.12,-.41),tape_pawl,Vector3(0,0,.20),.055)
	for medium in ["ribbon","tape"]:
		film_surfaces[medium] = []
		var master := film_material(medium == "tape")
		for i in 5:
			film_surfaces[medium].append(master.duplicate() if i else master)

func focus() -> Vector3:
	return carrier.to_global(Vector3(.65,11.5,-3.75)) if carrier else Vector3.ZERO

func apply(view, pose: Dictionary):
	if not lift_cam:
		return
	var angle := deg_to_rad(-2.0 * float(pose.get("shaft",0)))
	for id in ["RibbonLiftCam","RibbonFeedCam","TapeLiftCam","TapeFeedCam"]:
		parts[id].rotation.x = angle
	var lift := float(view.parts.RibbonLift.position.y - view.rest.RibbonLift.origin.y)
	var tape_lift := float(view.parts.CorrectionLift.position.y - view.rest.CorrectionLift.origin.y)
	parts.RibbonLiftArm.rotation.x = asin(clampf(lift/1.80,-.98,.98))
	parts.RibbonLiftFollower.rotation.x = -.45 * float(pose.get("ribbon_lift",0))
	parts.TapeLiftArm.rotation.x = asin(clampf(tape_lift/1.86,-.98,.98))
	roller.position.x = .16 * float(pose.get("ribbon_track",0))
	parts.RibbonLiftControl.rotation.y = -.18 * float(pose.get("ribbon_track",0))
	parts.RibbonFeedPawl.rotation.y = -.12 * float(pose.get("ribbon_feed_pawl",0))
	parts.TapeFeedPawl.rotation.y = -.20 * float(pose.get("tape_feed_pawl",0))
	parts.TapeFeedBellcrank.rotation.x = .26 * float(pose.get("tape_feed_pawl",0))
	var film := float(pose.get("ribbon_position",0))
	var tape := float(pose.get("tape_position",0))
	var wheel_angle := -TAU * film / 18.0
	parts.RibbonFeedWheel.rotation.y = wheel_angle
	for i in gears.size():
		gears[i].rotation.y = wheel_angle * float([1,-2.25,2.625,-2.625][i])
	var film_steps := float(pose.get("ribbon_material_step",film))
	var tape_steps := float(pose.get("tape_material_step",tape))
	var film_distance := film_steps*Inventory.RIBBON_STEP_CM
	var fill := 0.
	var inventory = view.media_inventory
	if inventory and inventory.entries.ribbon.starting_fill_known:
		fill = clampf(film_distance/float(Inventory.CAPACITY_CM.ribbon),0.,1.)
	# Cross-sectional area moves from the supply pack to the take-up.
	# Keep the molded hub, spokes and drive gear dimensions fixed.
	for side: int in film_packs:
		var full := FILM_SUPPLY_RADIUS
		var core := FILM_TAKEUP_RADIUS
		var fraction := fill if side>0 else 1.-fill
		var radius := sqrt(lerpf(core*core,full*full,fraction))
		var scale_ratio := radius/(core if side>0 else full)
		film_packs[side].scale = Vector3(scale_ratio,1.,scale_ratio)
	var hand_angle: float = view.parts.RibbonWindHub.rotation.y
	parts.RibbonSupplyCore.rotation.y = (hand_angle * 1.13 - film_distance) / 1.53
	parts.RibbonTakeupCore.rotation.y = hand_angle - film_distance / 1.13
	parts.TapeDriver.rotation.y = -TAU * tape / 12.0
	# The service pass resets the hub to its hand winding angle every frame.
	view.parts.RibbonWindHub.rotate_object_local(Vector3.UP,-film_distance / 1.13)
	for entry in rods:
		var a: Vector3 = entry[0].to_global(entry[1])
		var b: Vector3 = entry[2].to_global(entry[3])
		fit(entry[4],carrier.to_local(a),carrier.to_local(b),entry[5])
	for medium in view.consumable_spans:
		var travel := film_distance if medium == "ribbon" else tape_steps*Inventory.TAPE_STEP_CM
		var distance := 0.0
		for i in view.consumable_spans[medium].size():
			var span: MeshInstance3D = view.consumable_spans[medium][i]
			var material: ShaderMaterial = film_surfaces[medium][i]
			if not span.visible:
				continue
			if view.service.load_mode != medium:
				span.material_override = material
			material.set_shader_parameter("travel", travel)
			material.set_shader_parameter("start_distance",distance)
			distance += span.global_basis.x.length()

func anchor(view,id:String,parent:Node3D,position:Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = id
	parent.add_child(node)
	node.position = position
	view.parts[id] = node
	parts[id] = node
	return node

func surface(parent:Node3D,mesh:Mesh,material:Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.layers = LAYERS
	node.material_override = material
	parent.add_child(node)
	return node

func cylinder(parent:Node3D,a:Vector3,b:Vector3,radius:float,material:Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.height = a.distance_to(b)
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.radial_segments = 24
	mesh.rings = 0
	var node := surface(parent,mesh,material)
	node.quaternion = Quaternion(Vector3.UP,(b-a).normalized())
	node.position = (a+b)*.5
	return node

func fit(node:Node3D,a:Vector3,b:Vector3,width:float):
	var along := b-a
	if along.length_squared() < .000001:
		return
	node.transform = Transform3D(Basis(Quaternion(Vector3.UP,along.normalized())) * Basis.from_scale(
		Vector3(width,along.length(),width*.72)),(a+b)*.5)

func link(parent:Node3D,a:Vector3,b:Vector3,width:float,material:Material) -> Node3D:
	var node := surface(parent,BoxMesh.new(),material)
	fit(node,a,b,width)
	return node

func flexible_link(a:Node3D,tip:Vector3,b:Node3D,pin:Vector3,width:float):
	var node := surface(carrier,BoxMesh.new(),steel)
	rods.append([a,tip,b,pin,node,width])

func window_wheel(parent:Node3D,count:int,radius:float,height:=0.0):
	var sections: Array = []
	for i in range(count*4+1):
		var unit := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/(count*4))
		sections.append([unit*radius+Vector3.UP*(height+.045),unit*radius+Vector3.UP*(height-.045),
			unit*radius*.80+Vector3.UP*(height-.045),unit*radius*.80+Vector3.UP*(height+.045)])
	profile(parent,sections,dark)
	cylinder(parent,Vector3.UP*(height-.045),Vector3.UP*(height+.045),radius*.49,dark)
	for i in count:
		var axis := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/count)
		link(parent,axis*radius*.46+Vector3.UP*height,axis*radius*.83+Vector3.UP*height,radius*.10,steel)

func gear_disk(parent:Node3D,radius:float,teeth:int,h:float,material:Material):
	var sections: Array = []
	for i in range(teeth*4+1):
		var r := radius if i%4 in [1,2] else radius*.83
		var rim := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/(teeth*4))*r
		sections.append([Vector3.UP*(h+.065),rim+Vector3.UP*(h+.065),
			rim+Vector3.UP*(h-.065),Vector3.UP*(h-.065)])
	profile(parent,sections,material)

func cam_lobe(parent:Node3D,x:float,amplitude:float,kind:String):
	var sections: Array = []
	for i in range(97):
		var phase := i/96.0
		var lobe := smoothstep(timing.ribbon_start,timing.ribbon_end,phase)*(1.0-smoothstep(timing.restore,.96,phase))
		if kind == "feed":
			lobe = 1.0-smoothstep(.03,.29,phase)*(1.0-smoothstep(.69,.93,phase))
		elif kind == "tape":
			lobe = .5+.5*cos(TAU*phase*2.0)
		var radial := Vector3.UP.rotated(Vector3.RIGHT,TAU*phase)
		var rim := radial*(.34+amplitude*lobe)
		sections.append([Vector3.RIGHT*(x-.071),rim+Vector3.RIGHT*(x-.071),
			rim+Vector3.RIGHT*(x+.071),Vector3.RIGHT*(x+.071)])
	profile(parent,sections,steel)

func profile(parent:Node3D,sections:Array,material:Material):
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(-1)
	for i in range(sections.size()-1):
		for j in 4:
			var k := (j+1)%4
			for p in [sections[i][j],sections[i+1][j],sections[i][k],sections[i][k],sections[i+1][j],sections[i+1][k]]:
				mesh.add_vertex(p)
	mesh.generate_normals()
	surface(parent,mesh.commit(),material)

func film_material(tape:bool) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 film_color : source_color;
uniform float travel;
uniform float start_distance;
varying float x;
varying float y;
void vertex() {
	x = start_distance + (VERTEX.x + 0.5) * length(MODEL_MATRIX[0].xyz) - travel;
	y = VERTEX.y;
}
void fragment() {
	float grain = fract(sin(dot(floor(vec2(x * 51.0, y * 90.0)), vec2(19.1, 77.3))) * 1841.7);
	float sheen = sin(29.0 * x + 2.7 * sin(12.0 * x) + 4.0 * y);
	ALBEDO = film_color.rgb * (0.94 + 0.13 * sheen + 0.09 * grain);
	ROUGHNESS = 0.44 + 0.11 * grain;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("film_color",Color("#e8dfc8") if tape else Color("#36302e"))
	return material




