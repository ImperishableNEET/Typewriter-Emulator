extends RefCounted

# Positive rotation about the carrier's X axis moves the knob toward the operator.
static func apply(view, setting: float, released := false, rocker := 0.0, shaft := 0.0):
	view.rotate_part("ImpressionPrintCam", Vector3.RIGHT, fposmod(shaft * 2.0, 360.0))
	view.rotate_part("ImpressionFollower", Vector3.RIGHT, 13.5 * rocker)
	view.rotate_part("ImpressionLever", Vector3.RIGHT, (clampf(setting, 1.0, 5.0) - 3) * 6.0)
	if released and view.parts.has("ImpressionLever"):
		view.parts.ImpressionLever.rotate_object_local(Vector3.BACK, deg_to_rad(-4.2))
