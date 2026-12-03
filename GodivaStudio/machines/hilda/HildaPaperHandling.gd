extends RefCounted

const HINTS := {
	"Rest hinge":"Drag the outer channel to raise or fold the rest.",
	"Rest slide":"Pull the graduated tip upward to extend it. Push down to retract.",
	"Paper fence":"Slide the fence across the rear table.",
	"Paper release":"Click to release or grip the sheet.",
	"Loose stock":"Drag a postcard down to the platen, or Shift-drag a letter sheet. Turn either knob to roll it in.",
	"Released sheet":"Drag sideways to register, Shift-drag to straighten, or pull upward to remove."
}
var rig
var fence: MeshInstance3D
var paddle: MeshInstance3D
var card: MeshInstance3D
var start: Dictionary
var horizontal: Vector2
var vertical: Vector2
var pull_distance := 0.0
var staged := false
var stock := "Postcard"
var extra_feed := 0.0
var shifted := false
var token: Image

func box(label: String, dimensions: Vector3, color: Color) -> MeshInstance3D:
	var surface := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	surface.mesh = mesh
	rig.sheet.get_parent().add_child(surface)
	surface.global_transform = rig.sheet.global_transform
	rig.control_meshes[label] = [surface]
	return surface

func setup(host):
	rig = host
	for pair in [["Rest hinge","Paper rest rolled outer channel"],["Rest slide","Paper rest folded tip"]]:
		rig.control_meshes[pair[0]] = [rig.model.find_child(pair[1],true,false)]
	rig.control_meshes["Rest slide"].append(rig.model.find_child("Paper rest graduated slide",true,false))
	rig.control_meshes["Released sheet"] = [rig.sheet]
	fence = box("Paper fence",Vector3(.035,.15,.16),Color("#6d7273"))
	paddle = box("Paper release",Vector3(.095,.055,.18),Color("#444444"))
	card = box("Loose stock",Vector3(1,.012,1),Color("#ede5cf"))

func place(surface:MeshInstance3D, pos:Vector3, angle:float):
	surface.global_transform = rig.sheet.global_transform * Transform3D(Basis(Vector3.RIGHT,angle),pos)

func sync():
	var d:Dictionary = rig.writer.data
	place(fence,Vector3(float(d.edge_guide_mm)*.01,1.23,-1.27),0)
	place(paddle,Vector3(1.42,1.27,-1.18),-.8 if d.paper_loose else .15)
	card.visible = not d.sheet_loaded
	if d.sheet_loaded:
		staged = false
		stock = "Postcard"
	var dims:Vector2i = rig.writer.stock_dimensions(stock)
	var card_size := Vector3(dims.x*rig.COLUMN_PITCH/rig.writer.PITCH,.012,dims.y*rig.COLUMN_PITCH/rig.writer.PITCH)
	if card.mesh.size != card_size: card.mesh.size = card_size
	if rig.handle_grab != "Loose stock":
		place(card, card_position(1.0 if staged else 0.0),1.25)

func card_position(t:float)->Vector3:
	var height:float = rig.writer.stock_dimensions(stock).y*rig.COLUMN_PITCH/rig.writer.PITCH
	var width:float = rig.writer.stock_dimensions(stock).x*rig.COLUMN_PITCH/rig.writer.PITCH
	return rig.PLATEN_CENTER + Vector3(float(rig.writer.data.edge_guide_mm)*.01+width*.5, height*.48+.28*(1-t),-rig.PAPER_RADIUS-height*.14-.15*(1-t))

func begin(label:String, point:Vector3):
	rig.flush()
	var d:Dictionary = rig.writer.data
	token = rig.writer.raster
	start = {"support":rig.support_setting,"guide":d.edge_guide_mm,"side":d.paper_side,"skew":d.paper_skew,"half":d.half,"staged":staged,"stock":stock}
	if label == "Loose stock":
		stock = "Letter" if shifted else "Postcard"
		sync()
	horizontal = rig._screen_direction(point,Vector3.RIGHT)
	vertical = rig._screen_direction(point,Vector3.UP)
	pull_distance = 0

func displacement(offset:Vector2)->Vector2:
	var determinant := horizontal.cross(vertical)
	if absf(determinant)<.01: return Vector2.ZERO
	return Vector2(offset.cross(vertical),horizontal.cross(offset))/determinant

func fence_stop() -> float:
	var width: float = rig.writer.dimensions().x*rig.COLUMN_PITCH/rig.writer.PITCH
	return (float(rig.writer.data.edge_guide_mm)*.01+width*.5)*.025/rig.COLUMN_PITCH

func drag(label:String, offset:Vector2):
	if token != rig.writer.raster: return
	var amount := displacement(offset)
	var d:Dictionary = rig.writer.data
	match label:
		"Rest hinge","Rest slide":
			var base := 0.0 if label == "Rest hinge" else 1.0
			var travel := clampf(float(start.support)+amount.y/(.75 if base==0 else 1.17),base,base+1)
			rig.support_setting = roundi(travel)
			rig.support_travel = travel
			rig._pose_support()
			rig._shape_sheet(rig.writer.dimensions(),d.half)
		"Paper fence": d.edge_guide_mm = clampf(float(start.guide)+amount.x*100,-124,-42)
		"Loose stock":
			pull_distance = clampf(-amount.y/.28,0,1)
			place(card,card_position(pull_distance),1.25)
		"Released sheet":
			if not d.paper_loose: return
			if shifted:
				d.paper_skew = clampf(float(start.skew)+amount.x*.45,-.25,.25)
				if absf(d.paper_skew)<.012: d.paper_skew = 0.0
			else:
				d.paper_side = clampf(float(start.side)+amount.x*.025/rig.COLUMN_PITCH,minf(start.side,clampf(fence_stop(),-.8,.8)),.8)
				pull_distance = amount.y
				var desired:float = float(start.half)+amount.y*2*rig.writer.PITCH/(rig.COLUMN_PITCH*rig.writer.LEADING)
				d.half = clampf(desired,0,rig.writer.max_half())
				extra_feed = maxf(0,desired-d.half)
			rig.paper_shape = Vector3(-1,-1,-1)
	rig.sync()

func finish(label:String,cancel:bool):
	extra_feed = 0
	if token != rig.writer.raster: return
	var d:Dictionary = rig.writer.data
	if cancel:
		rig.support_setting = start.support
		d.edge_guide_mm = start.guide
		d.paper_side = start.side
		d.paper_skew = start.skew
		d.half = start.half
		staged = start.staged
		stock = start.stock
	elif label == "Paper release": d.paper_loose = not d.paper_loose
	elif label == "Loose stock": staged = pull_distance >= .75 or start.staged
	elif label == "Released sheet" and d.paper_loose and pull_distance > maxf(.45,(rig.writer.dimensions().y-rig.writer.BASE-start.half*rig.writer.LEADING*.5)*rig.COLUMN_PITCH/rig.writer.PITCH):
		rig.carriage_control_requested.emit("withdraw",1)
	elif label in ["Rest hinge","Rest slide"] and not rig.grab_moved:
		rig.support_setting = (0 if start.support else 1) if label=="Rest hinge" else (1 if start.support==2 else 2)
	rig.paper_shape = Vector3(-1,-1,-1)
	rig.carriage_controls_changed.emit()

func intake_length()->float:
	return (PI*rig.PAPER_RADIUS*rig.writer.PITCH/rig.COLUMN_PITCH+rig.writer.BASE)*2.0/rig.writer.LEADING

func remaining_feed()->float:
	return clampf(float(rig.writer.data.get("hilda_intake",0.0)),0,intake_length())

func roll_in(amount:float)->float:
	var remaining := remaining_feed()
	if remaining <= 0 or rig.writer.data.paper_loose: return amount
	var next := clampf(remaining-amount,0,intake_length())
	var moved := remaining-next
	rig.writer.data.hilda_intake = next
	rig.writer.data.platen_half += moved
	rig.writer.data.ratchet_half += moved
	rig.paper_shape = Vector3(-1,-1,-1)
	return amount-moved
