extends RefCounted
## A plain writing room seen only in polished metal: pale walls, a dark desk and
## a warm lamp to the upper left, as in the owner photographs. It is painted into
## an image because the Compatibility renderer reflects shader skies as black.

const SIZE := Vector2i(128, 64)

static func sky() -> Sky:
	var image := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBF)
	for y in SIZE.y:
		for x in SIZE.x:
			# PanoramaSkyMaterial centres the image on -Z, with +X to its right.
			var around := ((x + 0.5) / SIZE.x - 0.5) * TAU
			var down := (y + 0.5) / SIZE.y * PI
			image.set_pixel(x, y, _room(Vector3(sin(around) * sin(down), cos(down), -cos(around) * sin(down))))
	var material := PanoramaSkyMaterial.new()
	material.panorama = ImageTexture.create_from_image(image)
	var result := Sky.new()
	result.sky_material = material
	return result

static func _room(toward: Vector3) -> Color:
	# The desk brightens toward its far edge, where it picks up the wall.
	var desk := Vector3(0.05, 0.042, 0.036).lerp(Vector3(0.26, 0.24, 0.21), smoothstep(-0.95, -0.15, toward.y))
	var room := desk.lerp(Vector3(0.40, 0.385, 0.35), smoothstep(-0.10, 0.06, toward.y))
	room = room.lerp(Vector3(0.50, 0.485, 0.45), smoothstep(0.25, 0.85, toward.y))
	# A dim side of the room keeps edges readable on curved chrome.
	room *= lerpf(0.45, 1.0, smoothstep(-0.7, 0.5, toward.dot(Vector3(-0.8, 0.2, 0.5).normalized())))
	room += Vector3(1.0, 0.88, 0.70) * smoothstep(0.90, 0.955, toward.dot(Vector3(-0.65, 0.75, 0.35).normalized()))
	room += Vector3(0.28, 0.31, 0.35) * smoothstep(0.84, 0.93, toward.dot(Vector3(0.8, 0.45, 0.6).normalized()))
	# The panorama is decoded from sRGB, floating point or not.
	return Color(room.x, room.y, room.z).linear_to_srgb()
