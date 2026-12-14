extends RefCounted
## Letter landscape, fixed to Serena's centered carrier scale and initial platen line.

const Ink := preload("res://machines/serena/SerenaInk.gd")
const Publish := preload("res://Publish.gd")
const SheetWindow := preload("res://SheetWindow.gd")
const PIXELS_PER_INCH := 384
const PAGE_SIZE := Ink.STOCK_BOUNDS.size
# Line 47 remains inside the bottom edge at six lines per inch.
const FIRST_BASELINE := -Ink.STOCK_BOUNDS.position.y
const PAPER_COLOR := Color("#f3ead7")

var ink := Ink.new()

func image(sheet: Control, marks: Array[Dictionary], divisor := 1) -> Image:
	ink.update(marks, sheet.atlas, sheet.glyphs, sheet.source_baseline, sheet.inferred_glyphs, sheet.postcard)
	var stock := Ink.stock_bounds(sheet.postcard)
	var dimensions := stock.size / divisor
	var page := Image.create(dimensions.x, dimensions.y, false, Image.FORMAT_RGBA8)
	page.fill(PAPER_COLOR)
	if ink.texture:
		var impressions := ink.texture.get_image()
		var top := FIRST_BASELINE + roundi(ink.first_line * Ink.LINE_PIXELS - sheet.source_baseline)
		var origin := Vector2i(stock.size.x / 2 + ink.left_pixel, top)
		if divisor > 1:
			var reduced := (impressions.get_size() / divisor).max(Vector2i.ONE)
			impressions.resize(reduced.x, reduced.y, Image.INTERPOLATE_LANCZOS)
		page.blend_rect(impressions, Rect2i(Vector2i.ZERO, impressions.get_size()), origin / divisor)
	return page

static func render(sheet: Control, marks: Array[Dictionary]) -> Image:
	return new().image(sheet, marks)

static func save(path: String, page: Image) -> Error:
	match path.get_extension().to_lower():
		"png":
			var target := ProjectSettings.globalize_path(path)
			var pending := target + ".tmp"
			var error := page.save_png(pending)
			if error == OK:
				error = DirAccess.rename_absolute(pending, target)
			if error != OK and FileAccess.file_exists(pending):
				DirAccess.remove_absolute(pending)
			return error
		"pdf":
			return OK if Publish.pdf(path, page, page.get_size() == Ink.POSTCARD_BOUNDS.size, true) else ERR_CANT_CREATE
	return ERR_FILE_UNRECOGNIZED

static func preview() -> TextureRect:
	var panel := TextureRect.new()
	panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel

static func open_reader(host: Control, panel: Control, on_dock: Callable,
		accept_keys: Callable, on_release: Callable) -> Window:
	var reader := SheetWindow.new()
	reader.initialize(host, panel, Color("#18252d"), on_dock, accept_keys, on_release, host._input)
	var main := host.get_window()
	var screen := DisplayServer.screen_get_usable_rect(main.current_screen)
	reader.size = Vector2i(920, 700).clamp(reader.min_size, screen.size.max(reader.min_size))
	reader.position = reader.position.clamp(screen.position, (screen.end - reader.size).max(screen.position))
	reader.open(panel)
	return reader
