extends SceneTree
## Exercise Hilda's keyboard-to-paper contact with the physical margin stops clear.
var failures := PackedStringArray()
var desk
var writer

func _initialize():
	call_deferred("run")

func check(condition: bool, label: String):
	if not condition:
		failures.append(label)
		push_error(label)

func marked_pixels(image: Image, background: Color) -> int:
	var count := 0
	for y in 150:
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			if pixel.r < background.r - 0.015:
				count += 1
	return count

func start_card():
	writer.reset("Postcard")
	writer.data.touch = 0.0
	writer.data.alignment = 0.0
	writer.data.mechanical = false
	writer.data.carbon = true
	desk.machine.sync()
	check(desk.machine.set_margin_stop("left", writer.rail_left()), "Hilda's left stop reaches the rail end")
	check(desk.machine.set_margin_stop("right", writer.rail_right()), "Hilda's right stop reaches the rail end")

func queue_strike(column: int):
	writer.move_col(column)
	desk.machine.sync()
	desk.type_character("o", false, true, 0.8)

func center_on_edge(column: int, edge: float, skew: float):
	var width: float = writer.dimensions().x
	var center: float = writer.MARGIN + (column + 0.5) * writer.PITCH
	writer.data.paper_skew = skew
	writer.data.paper_side = (center - width * 0.5 - (edge - width * 0.5) / cos(skew)) * .0254 / writer.PITCH

func run():
	if OS.get_environment("HILDA_QA") != "isolated":
		quit(2)
		return
	change_scene_to_file("res://machines/hilda/HildaDesk.tscn")
	await process_frame
	await process_frame
	desk = current_scene
	writer = desk.writer
	desk.browse(-1)
	start_card()
	var background: Color = writer.raster.get_pixel(0, 0)
	var carbon_background: Color = writer.carbon_page.get_pixel(0, 0)
	var center: int = writer.bank_center_column()
	queue_strike(center)
	desk.machine.flush()
	var full := marked_pixels(writer.raster, background)
	var full_carbon := marked_pixels(writer.carbon_page, carbon_background)
	check(full > 10 and full_carbon > 10, "Centered strike prints on postcard and carbon")

	for side in ["left", "right"]:
		start_card()
		var outside: int = writer.rail_left() if side == "left" else writer.rail_right() - 1
		var edge: float = 0.0 if side == "left" else writer.dimensions().x
		var blank: PackedByteArray = writer.raster.get_data()
		var blank_carbon: PackedByteArray = writer.carbon_page.get_data()
		var ribbon_position: float = writer.data.ribbon_pos
		queue_strike(outside)
		desk.machine.flush()
		check(writer.raster.get_data() == blank and writer.carbon_page.get_data() == blank_carbon,
			"Hilda strikes the bare platen outside the " + side + " edge")
		check(writer.data.events.size() == 1 and not writer.data.events[0].miss and writer.data.ribbon_pos != ribbon_position,
			"Bare-platen strike completes and consumes ribbon")
		check(writer.data.col == outside + 1, "Bare-platen strike advances escapement")

		# Register the sheet after key selection while the slug is still in flight.
		var edge_column: int = -5 if side == "left" else writer.max_col() + 6
		queue_strike(edge_column)
		center_on_edge(edge_column, edge, -0.10 if side == "left" else 0.10)
		desk.machine.flush()
		var partial := marked_pixels(writer.raster, background)
		var partial_carbon := marked_pixels(writer.carbon_page, carbon_background)
		check(partial > 0 and partial < full and partial_carbon > 0 and partial_carbon < full_carbon,
			"Skewed " + side + " edge clips the impression at contact")
		var clipped: PackedByteArray = writer.raster.get_data()
		check(writer.export_image(false, 1).get_data() == clipped,
			"Export preserves the clipped edge impression")
		var edge_strike: Dictionary = writer.data.events.back()
		var skew: float = edge_strike.paper_skew
		edge_strike.paper_skew = 0.0
		check(writer.export_image(false, 1).get_data() != clipped,
			"Skew rotates the glyph footprint around its registered center")
		edge_strike.paper_skew = skew
		writer.data.paper_side = 0.0
		writer.data.paper_skew = 0.0
		queue_strike(center)
		desk.machine.flush()
		var reentry := marked_pixels(writer.raster, background) - partial
		check(absi(reentry - full) <= 10, "Moving onto the card restores a full impression despite ribbon wear")
		check(writer.pending_ink.is_empty(), "Every strike finishes its ink deposit")

	if failures.is_empty():
		print("HILDA_PAPER_EDGES_OK")
	quit(0 if failures.is_empty() else 1)
