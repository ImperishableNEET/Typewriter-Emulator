extends RefCounted
## Composites chronological ribbon impressions and correction tape footprints.

const CELL := Vector2i(32, 52)
const PIXELS_PER_UNIT := CELL.x / 10.0
const LINE_UNITS := 20.0
const LINE_PIXELS := int(LINE_UNITS * PIXELS_PER_UNIT)

const PIXELS_PER_CM := 384.0 / 2.54
const SPECIMEN_BASELINE := 36.0
const POSTCARD_BOUNDS := Rect2i(-1152, -128, 2304, 1536)
const STOCK_BOUNDS := Rect2i(-2112, -128, 4224, 3264)

var texture: ImageTexture
var left_pixel := 0
var first_line := 0.0
var provisional_color := Color("#242420")
var history: Array[Dictionary] = []
var masks: Dictionary = {}
var stock := STOCK_BOUNDS

static func stock_bounds(postcard: bool) -> Rect2i:
	return POSTCARD_BOUNDS if postcard else STOCK_BOUNDS

func tint_inferred(color: Color):
	if provisional_color == color:
		return
	provisional_color = color
	history.clear()
	masks.clear()
	texture = null

func update(marks: Array[Dictionary], atlas: Texture2D, glyphs: Dictionary, baseline: float,
		inferred_glyphs: Dictionary = {}, postcard := false) -> bool:
	var bounds_on_stock := stock_bounds(postcard)
	if history == marks and stock == bounds_on_stock:
		return false
	stock = bounds_on_stock
	history = marks.duplicate(true)
	texture = null
	if history.is_empty():
		return true

	# Stock space is centered on the first baseline, with y increasing down the page.
	var footprints: Array[Rect2i] = []
	var bounds := Rect2i()
	for mark in history:
		var rect := footprint(mark, baseline, stock)
		footprints.append(rect)
		if rect.has_area():
			bounds = bounds.merge(rect) if bounds.has_area() else rect
	if not bounds.has_area():
		return true
	left_pixel = bounds.position.x
	first_line = float(bounds.position.y + baseline) / LINE_PIXELS
	var sheet := Image.create(bounds.size.x, bounds.size.y, false, Image.FORMAT_RGBA8)
	var atlas_image := atlas.get_image() if atlas else null
	if atlas_image and atlas_image.is_compressed():
		atlas_image.decompress()
	for i in history.size():
		var mark := history[i]
		var rect := footprints[i]
		if not rect.has_area():
			continue
		var face := String(mark.face)
		var setting := clampi(int(mark.get("impression_setting", 3)), 1, 5)
		var cache_key := face if setting == 3 else "%s/%d" % [face, setting]
		if not masks.has(cache_key):
			var specimen := make_mask(face, atlas_image, glyphs, inferred_glyphs, roundi(baseline))
			if setting != 3:
				adjust_transfer(specimen, setting)
			masks[cache_key] = specimen
		var mask: Image = masks[cache_key]
		if mark.has("media_top") or mark.has("media_bottom"):
			mask = clipped_band(mask, float(mark.get("media_top",0.)), float(mark.get("media_bottom",1.)))
		var skew := float(mark.get("paper_skew", 0.0))
		var grip := grip_offset(mark)
		var fractional := not grip.is_equal_approx(grip.round())
		var origin := placement(mark, grip)
		var cell_origin := origin.round() - Vector2(CELL.x / 2.0, roundf(baseline))
		var destination := rect.position - bounds.position
		if skew == 0.0 and not fractional:
			if mark.get("kind", "strike") == "lift":
				var placement := Vector2i(cell_origin) - bounds.position
				lift(sheet, mask, placement.x, placement.y)
				continue
			var source := Rect2i(rect.position - Vector2i(cell_origin), rect.size)
			sheet.blend_rect(mask, source, destination)
			continue
		# Sample the oriented typeface or matching lift-off tape at pixel centers.
		for y in rect.size.y:
			for x in rect.size.x:
				var point := Vector2i(x, y)
				var stock := Vector2(rect.position + point) + Vector2(0.5, 0.5)
				var local := (stock - origin).rotated(skew) + Vector2(CELL.x / 2.0, baseline)
				var ink := sample_mask(mask, local, fractional)
				if ink.a <= 0.0:
					continue
				var existing := sheet.get_pixelv(destination + point)
				if mark.get("kind", "strike") == "lift":
					existing.a = maxf(0.0, existing.a - ink.a)
				else:
					existing = existing.blend(ink)
				sheet.set_pixelv(destination + point, existing)
	texture = ImageTexture.create_from_image(sheet)
	return true

# Approximate the film transferred at the selected impact velocity. Keep the
# scanned specimen at the normal setting and its original footprint at all five.
func clipped_band(mask: Image, top: float, bottom: float) -> Image:
	var result := mask.duplicate() as Image
	for y in mask.get_height():
		var overlap := clampf(minf(y+1.,bottom*mask.get_height())-maxf(y,top*mask.get_height()),0.,1.)
		if overlap >= 1.: continue
		for x in mask.get_width():
			var c := mask.get_pixel(x,y)
			c.a *= overlap
			result.set_pixel(x,y,c)
	return result

func adjust_transfer(mask: Image, setting: int):
	var density := 1.0 + (setting - 3) * 0.20
	for y in mask.get_height():
		for x in mask.get_width():
			var ink := mask.get_pixel(x, y)
			if ink.a > 0.0:
				ink.a = clampf(ink.a * density, 0.0, 1.0)
				mask.set_pixel(x, y, ink)

static func contact(mark: Dictionary) -> Vector2:
	var side := float(mark.get("paper_offset", 0.0))
	var machine := Vector2(float(mark.position) * PIXELS_PER_UNIT - side * PIXELS_PER_CM,
		float(mark.get("line", 0.0)) * LINE_PIXELS)
	return machine.rotated(-float(mark.get("paper_skew", 0.0))) + grip_offset(mark)

static func grip_offset(mark: Dictionary) -> Vector2:
	# Translate back from the fixed type guide into the moving sheet. An
	# upward sheet shift places both ribbon and tape lower on the stock.
	var grip := Vector2(-float(mark.get("grip_dx", 0.0)), float(mark.get("grip_feed", 0.0))) * PIXELS_PER_CM
	return grip.rotated(-float(mark.get("paper_skew", 0.0)))

static func placement(mark: Dictionary, grip: Vector2) -> Vector2:
	var origin := contact(mark)
	if float(mark.get("paper_skew", 0.0)) == 0.0 and not grip.is_equal_approx(grip.round()):
		# Start from the exact old aligned raster when applying subpixel slip.
		return (origin - grip).round() + grip
	return origin

static func footprint(mark: Dictionary, baseline: float, bounds_on_stock := STOCK_BOUNDS) -> Rect2i:
	var grip := grip_offset(mark)
	var fractional := not grip.is_equal_approx(grip.round())
	var origin := placement(mark, grip)
	var angle := -float(mark.get("paper_skew", 0.0))
	var bearing := Vector2(CELL.x / 2.0, baseline)
	if angle == 0.0 and not fractional:
		return Rect2i(Vector2i(origin.round() - bearing.round()), CELL).intersection(bounds_on_stock)
	var corner := origin + (-bearing).rotated(angle)
	var bounds := Rect2(corner, Vector2.ZERO)
	for edge in [Vector2(CELL.x, 0), Vector2(0, CELL.y), Vector2(CELL)]:
		bounds = bounds.expand(corner + edge.rotated(angle))
	if fractional:
		bounds = bounds.grow(1.0)
	var start := Vector2i(bounds.position.floor())
	return Rect2i(start, Vector2i(bounds.end.ceil()) - start).intersection(bounds_on_stock)

func sample_mask(mask: Image, local: Vector2, fractional: bool) -> Color:
	var cell := Rect2i(Vector2i.ZERO, CELL)
	if not fractional:
		var pixel := Vector2i(local.floor())
		return mask.get_pixelv(pixel) if cell.has_point(pixel) else Color.TRANSPARENT
	var sample := local - Vector2(0.5, 0.5)
	var lower := Vector2i(sample.floor())
	var weight := sample - Vector2(lower)
	var result := Color(0.0, 0.0, 0.0, 0.0)
	for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
		var pixel: Vector2i = lower + offset
		if not cell.has_point(pixel):
			continue
		var factor := (weight.x if offset.x else 1.0 - weight.x) * (weight.y if offset.y else 1.0 - weight.y)
		var tint := mask.get_pixelv(pixel)
		var alpha := tint.a * factor
		result += Color(tint.r * alpha, tint.g * alpha, tint.b * alpha, alpha)
	return Color(result.r / result.a, result.g / result.a, result.b / result.a, result.a) if result.a > 0.0 else Color.TRANSPARENT

func lift(sheet: Image, mask: Image, left: int, top := 0):
	var origin := Vector2i(left, top)
	var region := Rect2i(origin, mask.get_size()).intersection(Rect2i(Vector2i.ZERO, sheet.get_size()))
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var contact_alpha := mask.get_pixel(x - left, y - top).a
			if contact_alpha > 0.0:
				var ink := sheet.get_pixel(x, y)
				ink.a = maxf(0.0, ink.a - contact_alpha)
				sheet.set_pixel(x, y, ink)

func make_mask(face: String, atlas: Image, glyphs: Dictionary, inferred_glyphs: Dictionary,
		baseline: int) -> Image:
	if atlas and (glyphs.has(face) or inferred_glyphs.has(face)):
		var inferred := not glyphs.has(face)
		var cell: Array = inferred_glyphs[face] if inferred else glyphs[face]
		var specimen := atlas.get_region(Rect2i(cell[0], cell[1], cell[2], cell[3]))
		specimen.convert(Image.FORMAT_RGBA8)
		if inferred and provisional_color != Color("#242420"):
			for y in CELL.y:
				for x in CELL.x:
					var ink := provisional_color
					ink.a = specimen.get_pixel(x, y).a
					specimen.set_pixel(x, y, ink)
		return specimen

	var mask := Image.create(CELL.x, CELL.y, false, Image.FORMAT_RGBA8)
	if face.is_empty():
		return mask
	var server := TextServerManager.get_primary_interface()
	var font := ThemeDB.fallback_font
	var font_size := Vector2i(27, 0)
	for rid in font.get_rids():
		var glyph := server.font_get_glyph_index(rid, font_size.x, face.unicode_at(0), 0)
		if glyph == 0:
			continue
		server.font_render_glyph(rid, font_size, glyph)
		var index := server.font_get_glyph_texture_idx(rid, font_size, glyph)
		if index < 0:
			continue
		var page := server.font_get_texture_image(rid, font_size, index)
		var region := Rect2i(server.font_get_glyph_uv_rect(rid, font_size, glyph))
		var bearing := server.font_get_glyph_offset(rid, font_size, glyph)
		var advance := server.font_get_glyph_advance(rid, font_size.x, glyph).x
		var origin := Vector2i(roundi((CELL.x - advance) / 2.0 + bearing.x),
			baseline + roundi(bearing.y))
		for y in region.size.y:
			for x in region.size.x:
				var target := origin + Vector2i(x, y)
				if Rect2i(Vector2i.ZERO, CELL).has_point(target):
					var ink := provisional_color
					ink.a = page.get_pixelv(region.position + Vector2i(x, y)).a
					mask.set_pixelv(target, ink)
		break
	return mask
