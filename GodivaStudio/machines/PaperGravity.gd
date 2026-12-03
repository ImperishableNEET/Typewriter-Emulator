extends RefCounted
## Cross-section of an unsupported elastic strip under its own weight.
## Coordinates are height and rearward travel. Sampling by arc length keeps
## a change of curvature from feeding material through the nip.
static func arc(run: float, angle: float, curvature: float) -> Vector2:
	var end := maxf(-1.48, angle-curvature*run)
	var remaining := maxf(0.,run-(angle-end)/curvature)
	return Vector2((cos(end)-cos(angle))/curvature,(sin(angle)-sin(end))/curvature) + remaining*Vector2(sin(end),cos(end))

## Pull must first take up the difference between material length and chord.
## A sideways bend or push toward the nip can leave the entire print line still.
static func tension(chord: Vector3, delta: Vector3, length: float, hold: float) -> float:
	return maxf(0., (chord+delta).length()-maxf(length,chord.length())-hold)
