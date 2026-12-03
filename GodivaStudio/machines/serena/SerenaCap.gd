extends Button
## A click makes a full stroke. A vertical drag can stop short of engagement.
signal depth_changed(depth: float)

var pressed_at := Vector2.ZERO
var dragging := false
var tracking := false

func _gui_input(event: InputEvent):
	if disabled:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pressed_at = event.position
			tracking = true
			dragging = false
		elif tracking:
			if not dragging:
				depth_changed.emit(1.0)
			depth_changed.emit(0.0)
			tracking = false
			queue_redraw()
		accept_event()
	elif tracking and event is InputEventMouseMotion:
		var travel: float = event.position.y - pressed_at.y
		dragging = dragging or absf(travel) > 3.0
		if dragging:
			depth_changed.emit(clampf(travel / 24.0, 0.0, 1.0))
		accept_event()

func cancel():
	if tracking:
		depth_changed.emit(0.0)
	tracking = false
	dragging = false
