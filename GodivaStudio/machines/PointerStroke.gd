extends RefCounted
## Maps pointer travel onto a key depth. The machine decides what a trip does.

const Velocity := preload("res://TravelVelocity.gd")
const DRAG_THRESHOLD := 3.0

var origin := Vector2.ZERO
var axis := Vector2.DOWN
var pixels := 24.0
var depth := 0.0
var moved := false
var tripped := false
var velocity := Velocity.new()

func begin(pointer: Vector2, motion: Vector2) -> void:
	origin = pointer
	axis = motion.normalized() if motion.length_squared() > 1.0 else Vector2.DOWN
	pixels = maxf(20.0, motion.length())
	depth = 0.0
	moved = false
	tripped = false
	velocity.reset(0.0)

func drag(pointer: Vector2, physical_depth := -1.0) -> float:
	var offset := pointer - origin
	moved = moved or offset.length_squared() > DRAG_THRESHOLD * DRAG_THRESHOLD
	var requested := physical_depth if physical_depth >= 0.0 else offset.dot(axis) / pixels
	depth = clampf(requested, 0.0, 1.0) if moved else 0.0
	velocity.record(depth)
	return depth

func strength() -> float:
	return clampf(inverse_lerp(0.7, 10.0, velocity.speed()), 0.0, 1.0)
