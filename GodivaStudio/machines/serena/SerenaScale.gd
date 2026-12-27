extends Control
## IBM service pp. 32, 52, 62 and Adjustment Parts p. 16, item 89.
## Rear view. Dimensions normalized by pivot-to-axle height, not mm.
const AXLE := Vector2(.20,-1.)
const RADIUS := .15
const LBF := 4.4482216152605
const GF := .00980665
const LOW := 1.875*LBF
const HIGH := 2.*LBF
const REFERENCE := (LOW+HIGH)*.5
const UNITS := [LBF,1.,GF]
var angle := 0.
var reading := REFERENCE

# Positive angle raises the right end of the gauge. Force points left.
static func axis(degrees: float) -> Vector2:
	return Vector2.RIGHT.rotated(-deg_to_rad(degrees))

static func ratio(degrees: float) -> float:
	var top := AXLE+Vector2.UP*RADIUS
	var bottom := AXLE+Vector2.DOWN*RADIUS
	var tape_moment := top.cross(Vector2.RIGHT)+bottom.cross(Vector2.RIGHT)
	return tape_moment/AXLE.cross(axis(degrees))

static func predict(pull: float, friction: float, degrees: float) -> Dictionary:
	# Slow approach to the lower stop, no stop reaction or inertial torque.
	var tension := REFERENCE*.5*(pull-friction)
	return {"valid":pull>1.01*friction,"tension":tension,"force":tension*ratio(degrees)}

static func format_force(n: float) -> String:
	return "%.4f lbf   ·   %.2f N   ·   %.1f gf" % [n/LBF,n,n/GF]

static func band(n: float) -> String:
	if n<LOW-1.e-7: return "below"
	if n>HIGH+1.e-7: return "above"
	return "within"

func _init():
	custom_minimum_size = Vector2(540,203)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func caption(at: Vector2, text: String, color := Color("#d4e5e9")):
	draw_string(get_theme_default_font(),at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,14,color)

func arrow(a: Vector2,b: Vector2,color: Color):
	var unit := (b-a).normalized()
	draw_line(a,b,color,2.,true)
	draw_colored_polygon(PackedVector2Array([b,b-unit*9.+unit.orthogonal()*4.,b-unit*9.-unit.orthogonal()*4.]),color)

func _draw():
	var pivot := Vector2(146,176)
	var h := 124.
	var hub := pivot+AXLE*h
	var r := RADIUS*h
	var tape := Color("#7bd5c7")
	var scale := Color("#ffc370")
	draw_rect(Rect2(Vector2.ZERO,size),Color("#14262e"))
	draw_polyline(PackedVector2Array([pivot,pivot+Vector2(-23,-49),hub+Vector2(-45,39),hub]),Color("#78919c"),15.,true)
	draw_circle(pivot,8.,Color("#cad4d9"))
	draw_circle(pivot,4.,Color("#243640"))
	draw_circle(hub,r,Color("#506779"))
	draw_arc(hub,r,0,TAU,64,tape,2.,true)
	for sign_y in [-1.,1.]:
		var origin := hub+Vector2(0,r*sign_y)
		arrow(origin,origin+Vector2(245,0),tape)
	caption(Vector2(424,36),"Tape",tape)
	caption(Vector2(424,75),"Tape",tape)
	draw_rect(Rect2(151,90,8,82),Color("#7d929a"))
	draw_line(Vector2(136,101),Vector2(167,101),Color.WHITE,4.)
	draw_line(Vector2(136,94),Vector2(136,108),Color.WHITE,3.)
	caption(Vector2(173,108),"Lowercase stop")
	caption(Vector2(22,182),"Arm pivot")
	caption(Vector2(12,20),"Rear view")
	var direction := axis(angle)
	arrow(hub+direction*67.,hub,scale)
	draw_line(hub+direction*67.,hub+direction*104.,scale,8.,true)
	caption(Vector2(263,144),"Opposing scale force",scale)
	caption(Vector2(263,167),("%.4f lbf" % (reading/LBF)) if reading>=0. else "No free return",scale)
	caption(Vector2(263,190),"Right end raised" if angle>0. else ("Right end lowered" if angle<0. else "Horizontal · IBM setup"))
