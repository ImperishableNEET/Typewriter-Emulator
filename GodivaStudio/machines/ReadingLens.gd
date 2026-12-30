extends RefCounted

const EXTRA := 8.
static func step(inward: bool) -> float:
	return .9 if inward else 1./.9

static func shift(offset: Vector2, pixel: Vector2, size: Vector2, old: float, current: float) -> Vector2:
	if current >= 1.: return Vector2.ZERO
	return offset + (2.*pixel-size)*Vector2(1,-1)/size.y*(old-current)

# Godot 4.4's project_ray_normal ignores the off-axis lens shift.
static func screen_ray(cam: Camera3D, pixel: Vector2) -> Vector3:
	if cam.projection != Camera3D.PROJECTION_FRUSTUM:
		return cam.project_ray_normal(pixel)
	var viewport := cam.get_viewport().get_visible_rect().size
	var xy := (pixel-viewport*.5)*Vector2(1,-1)*cam.size/viewport.y + cam.frustum_offset
	return (cam.global_basis*Vector3(xy.x,xy.y,-cam.near)).normalized()
