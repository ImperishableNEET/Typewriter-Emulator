extends Control
## Operator-facing horizontal scale, in the same physical units as the mechanism.
signal moved(side: String, position: int)
const Cycle := preload("res://machines/serena/SelectricCycle.gd")
var left := -600
var right := 600
var carrier := -600.0
var pitch := 12
var stops: Array = []
var dragging := ""
const EDGE := 18.0
const FIRST := Cycle.MIN_POSITION
const LAST := Cycle.MAX_POSITION

func _ready():
	custom_minimum_size.y = 52
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	tooltip_text = "Slide L or R to set a margin. The left stop can move as far right as the carrier pointer. Green ticks mark tabs."

func x_at(value: float) -> float:
	return remap(value, FIRST, LAST, EDGE, size.x - EDGE)

func _draw():
	var ink := Color("#cedde1")
	var accent := Color("#9dd4bb")
	draw_line(Vector2(EDGE, 25), Vector2(size.x - EDGE, 25), ink)
	var step := 12 if pitch == 10 else 10
	for p in range(FIRST, LAST + 1, step):
		# The engraved ruler starts 6.5 inches left of the machine center.
		var column := roundi(float(p - FIRST) / step)
		var x := x_at(p)
		draw_line(Vector2(x, 25), Vector2(x, 20 if column % 5 else 16), ink)
		if column % 10 == 0:
			draw_string(ThemeDB.fallback_font, Vector2(x - 7, 13), str(column), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink)
	for stop in stops:
		var x := x_at(Cycle.tab_tooth(stop, step))
		draw_line(Vector2(x, 25), Vector2(x, 32), accent, 3)
	for pair in [[left, "L"], [right, "R"]]:
		var x := x_at(pair[0])
		draw_rect(Rect2(x - 10, 31, 20, 20), Color("#486576"))
		draw_string(ThemeDB.fallback_font, Vector2(x - 4, 46), pair[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	var x := x_at(carrier)
	draw_colored_polygon(PackedVector2Array([Vector2(x - 4, 17), Vector2(x + 4, 17), Vector2(x, 24)]), Color("#ffd787"))

func _gui_input(event: InputEvent):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var x: float = event.position.x
			dragging = "left" if absf(x - x_at(left)) <= absf(x - x_at(right)) else "right"
		else:
			dragging = ""
		accept_event()
	if not dragging.is_empty() and (event is InputEventMouseMotion or event is InputEventMouseButton):
		var unit := 12 if pitch == 10 else 10
		var position := remap(event.position.x, EDGE, size.x - EDGE, FIRST, LAST)
		moved.emit(dragging, clampi(FIRST + roundi((position - FIRST) / unit) * unit, FIRST, LAST))
