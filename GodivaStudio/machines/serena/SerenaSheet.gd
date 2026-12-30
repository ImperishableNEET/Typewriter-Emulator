extends Control
## The diagnostic reader enlarges a stretch of the same physical sheet.

const ATLAS_PATH := "res://machines/serena/specimen.png"
const GLYPH_PATH := "res://machines/serena/specimen.json"
const INK := Color("#24241d")
const BASELINE := 132.0
const INCH_PIXELS := 192.0
const Ink := preload("res://machines/serena/SerenaInk.gd")
const DISPLAY_SCALE := INCH_PIXELS / 120.0 / Ink.PIXELS_PER_UNIT

var paper_ink := Ink.new()
var shared_ink: Ink

func display_ink() -> Ink:
	# The diagnostic tint belongs only to the close reader. Never apply it
	# to the platen or reuse a page from a different stock or replay step.
	if shared_ink and shared_ink.provisional_color == paper_ink.provisional_color \
			and shared_ink.stock == Ink.stock_bounds(postcard) and shared_ink.history == marks:
		return shared_ink
	paper_ink.update(marks, atlas, glyphs, source_baseline, inferred_glyphs, postcard)
	return paper_ink
var atlas: Texture2D
var glyphs: Dictionary
var inferred_glyphs: Dictionary
var source_baseline := 37.0
var marks: Array[Dictionary] = []
var cursor := -600.0
var anchor := -600
var active_line := 0.0
var paper_loaded := true
var postcard := false
var paper_offset := 0.0
var paper_skew := 0.0
var paper_grip_registration := Vector2.ZERO

func _ready():
	clip_contents = true
	custom_minimum_size = Vector2(250, 180)
	if ResourceLoader.exists(ATLAS_PATH):
		atlas = load(ATLAS_PATH)
	if FileAccess.file_exists(GLYPH_PATH):
		var data = JSON.parse_string(FileAccess.get_file_as_string(GLYPH_PATH))
		if data is Dictionary:
			glyphs = data.get("glyphs", {})
			inferred_glyphs = data.get("inferred_glyphs", {})
			source_baseline = float(data.get("baseline", source_baseline))

func x_on_paper(position: float) -> float:
	return 24.0 + (position - anchor) * INCH_PIXELS / 120.0

func show_glyph_sources(enabled: bool):
	paper_ink.tint_inferred(Color("#48738a") if enabled else Color("#242420"))
	queue_redraw()

func _draw():
	if not paper_loaded:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#343f41"))
		return
	var pivot := Vector2(x_on_paper(0.0) + paper_offset * Ink.PIXELS_PER_CM * DISPLAY_SCALE,
		BASELINE - active_line * Ink.LINE_PIXELS * DISPLAY_SCALE)
	pivot += Vector2(paper_grip_registration.x, -paper_grip_registration.y) * Ink.PIXELS_PER_CM * DISPLAY_SCALE
	draw_rect(Rect2(Vector2.ZERO, size), Color("#343f41"))
	draw_set_transform(pivot, paper_skew, Vector2.ONE * DISPLAY_SCALE)
	draw_rect(Rect2(Ink.stock_bounds(postcard)), Color("#f3ead7"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_line(Vector2(0, BASELINE + 1), Vector2(size.x, BASELINE + 1), Color("#d7cdb7"))
	var font := ThemeDB.fallback_font
	var first := floori(anchor / 120.0)
	for inch in range(first, first + ceili(size.x / INCH_PIXELS) + 2):
		var x := x_on_paper(inch * 120)
		draw_line(Vector2(x, 45), Vector2(x, 53), Color("#9c927e"))
		draw_string(font, Vector2(x - 5, 36), "%d" % (inch + 5), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
	var ink := display_ink()
	if ink.texture:
		draw_set_transform(pivot, paper_skew, Vector2.ONE * DISPLAY_SCALE)
		var top_left := Vector2(ink.left_pixel, ink.first_line * Ink.LINE_PIXELS - source_baseline)
		draw_texture_rect(ink.texture, Rect2(top_left, ink.texture.get_size()), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var x := x_on_paper(cursor)
	draw_colored_polygon(PackedVector2Array([
		Vector2(x, BASELINE + 6), Vector2(x - 4, BASELINE + 13), Vector2(x + 4, BASELINE + 13)]),
		Color("#486f89"))
