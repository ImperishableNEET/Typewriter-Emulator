extends Node2D
## Project part labels onto a machine's inspection viewport.

var camera: Camera3D
var parts: Dictionary
var captions: Array = []
var active_parts := {}

func captions_for_view() -> Array:
	return captions

func _draw():
	var bounds := get_viewport_rect()
	var font := ThemeDB.fallback_font
	var occupied: Array[Rect2] = []
	for item in captions_for_view():
		var node: Node3D = parts.get(item[0])
		if not node or not node.is_visible_in_tree() or camera.is_position_behind(node.global_position):
			continue
		var anchor := camera.unproject_position(node.global_position)
		if not bounds.has_point(anchor):
			continue
		var label: String = item[1]
		var size := Vector2(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 12, 22)
		var pos := (anchor + Vector2(item[2])).clamp(Vector2.ZERO, (bounds.size - size).max(Vector2.ZERO))
		var rect := Rect2(pos, size)
		for existing in occupied:
			if rect.intersects(existing):
				rect.position.y = clampf(existing.end.y + 3, 0, maxf(0, bounds.size.y - size.y))
		occupied.append(rect)
		var engaged := bool(active_parts.get(item[0], false))
		draw_line(anchor, anchor.clamp(rect.position, rect.end), Color("#ffcc74") if engaged else Color("#bad2d6"), 1.2, true)
		draw_circle(anchor, 2, Color("#d9e8e9"))
		draw_rect(rect, Color("#62451bef") if engaged else Color("#18282aee"))
		draw_string(font, rect.position + Vector2(6, 15), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#f1f1e8"))
