extends AcceptDialog
## Projected metal in the current relief reconstruction, in mm².
const Sheet = preload("res://machines/serena/SerenaSheet.gd")
var glyph: OptionButton
var force: HSlider
var fraction: HSlider
var reading: Label
var areas := {}
var inferred := {}
var preview: TextureRect

func inspect():
	if areas.is_empty():
		build()
	refresh()
	popup_centered()

func build():
	glyph = OptionButton.new()
	force = HSlider.new()
	fraction = HSlider.new()
	reading = Label.new()
	preview = TextureRect.new()
	title = "Serena   ·   Type element materials"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",10)
	add_child(box)
	var heading := Label.new()
	heading.text = "Prestige Elite 72    /    Projected face pressure"
	box.add_child(heading)
	var row := HBoxContainer.new()
	box.add_child(row)
	preview.custom_minimum_size = Vector2(88,128)
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(preview)
	row.add_child(reading)
	var spec = JSON.parse_string(FileAccess.get_file_as_string(Sheet.GLYPH_PATH))
	var atlas: Image = load(Sheet.ATLAS_PATH).get_image()
	if atlas.is_compressed(): atlas.decompress()
	inferred = spec.inferred_glyphs
	var tiles: Dictionary = inferred.merged(spec.glyphs,true)
	var keys := tiles.keys()
	keys.sort()
	for ch in keys:
		var r = tiles[ch]
		var image := atlas.get_region(Rect2i(r[0],r[1],r[2],r[3]))
		image.convert(Image.FORMAT_RGBA8)
		var pixels := 0
		for y in image.get_height():
			for x in image.get_width():
				var raised := image.get_pixel(x,y).a >= .30
				if raised: pixels += 1
				image.set_pixel(x,y,Color("#c4ddd7") if raised else Color("#24332f"))
		image.flip_x()
		areas[ch] = pixels*pow(25.4/spec.specimen_pitch_cpi/r[2],2)
		glyph.add_item(ch)
		glyph.set_item_metadata(glyph.item_count-1,ImageTexture.create_from_image(image))
	glyph.select(keys.find("e"))
	box.add_child(glyph)
	glyph.item_selected.connect(func(_i): refresh())
	for control in [force,fraction]:
		var label := Label.new()
		label.text = "Assumed normal load" if control==force else "Fraction of raised area touching"
		box.add_child(label)
		box.add_child(control)
		control.min_value = 1 if control==force else 10
		control.max_value = 50 if control==force else 100
		control.value = 10 if control==force else 100
		control.value_changed.connect(func(_v): refresh())
	var note := Label.new()
	note.text = "Mirrored die view from the modeled print sample.\nMean pressure only. Ribbon compliance, plating and\npermanent damage are unresolved. No change to typing."
	box.add_child(note)

func refresh():
	var ch := glyph.get_item_text(glyph.selected)
	preview.texture = glyph.get_item_metadata(glyph.selected)
	var area: float = areas[ch]*fraction.value*.01
	reading.text = "%s    ·    %s\nRaised area   %.3f mm²\nContact   %.0f%%    ·    %.3f mm²\nLoad   %.0f N\nMean pressure   %.2f MPa" % [
		ch,"Inferred" if ch in inferred else "Specimen",areas[ch],fraction.value,area,force.value,force.value/area]
