extends RefCounted

# Fig. 6 and print adjustment 1: the eccentric is high at the forward stop.
# Its rearward component drives both adjusting plates and the paper carriage.
const DEGREES_PER_POSITION := 7.0
const ECCENTRICITY_CM := 0.20

static func apply(view, value: float) -> void:
	var angle := clampf(value, 0.0, 4.0) * DEGREES_PER_POSITION
	view.rotate_part("CopyControlLever", Vector3.RIGHT, -angle)
	var offset := Vector3.FORWARD * ECCENTRICITY_CM * sin(deg_to_rad(angle))
	view.service_displacement("CopyCarriage", offset)
	# These meshes are siblings so their parent can animate paper insertion.
	view.platen_paper.position = offset
	view.platen_ink.position = offset
