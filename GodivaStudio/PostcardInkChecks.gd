extends SceneTree
## Run with --headless --path GodivaStudio --script res://PostcardInkChecks.gd.
const Writer=preload("res://Writer.gd")
var failures := 0

func _initialize():
	call_deferred("run")

func check(condition:bool,message:String):
	if condition:return
	failures+=1
	push_error(message)

func ink_pixels(image: Image) -> int:
	var count := 0
	for y in range(40,95):
		for x in image.get_width():
			if image.get_pixel(x,y).r < .94: count+=1
	return count

func edge_strike(writer, target_x: float) -> int:
	writer.reset("Postcard")
	writer.data.alignment=0.
	writer.data.left=writer.rail_left()
	writer.data.right=writer.rail_right()
	writer.move_col(0)
	var nominal_x: float = writer.MARGIN + writer.PITCH*.5
	writer.data.paper_side=(nominal_x-target_x)*.025/writer.PITCH
	var ribbon_before: float = writer.data.ribbon_pos
	var event: Dictionary = writer.action("m",1000)
	check(not event.is_empty() and writer.data.col==1 and writer.data.ribbon_pos!=ribbon_before,
		"paper edges do not interrupt the mechanical strike or ribbon feed")
	return ink_pixels(writer.raster)

func run():
	var godiva=load("res://machines/godiva/Godiva.tres")
	var writer=Writer.new(godiva.load_manifest(),godiva)
	writer.reset("Postcard")
	writer.data.alignment=0.
	writer.postcard_registration=Vector2(.05,0.)
	var event:Dictionary=writer.action("a",1000,true)
	check(is_equal_approx(event.dx,-28.) and is_zero_approx(event.dy),"a rightward card shift moves the pending mark left")
	writer.postcard_registration=Vector2(0.,.025)
	writer.deposit(event)
	check(is_zero_approx(event.dx) and is_equal_approx(event.dy,14.),"the strike records actual upward feed at contact, replacing the pending shift")
	var deposited:PackedByteArray=writer.raster.get_data()
	writer.postcard_registration=Vector2(-.2,-.1)
	writer.deposit(event)
	check(writer.export_image(false,1).get_data()==deposited,"replaying a struck card keeps the same mark after grip changes")
	var path := "user://postcard-ink-check-%s.godiva" % Time.get_ticks_usec()
	var restored=Writer.new(godiva.load_manifest(),godiva)
	restored.data.postcard_flex=[0.,0.,0.,0.,0.,0.,0.,0.,0.,false]
	check(writer.save_file(path) and restored.load_file(path),"the card draft saves and opens")
	check(restored.raster.get_data()==deposited,"the reopened card keeps the same marks")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	writer.reset("Postcard")
	writer.data.alignment=0.
	writer.data.paper_side=.015
	writer.data.paper_skew=.11
	var nominal:Dictionary=writer.action("a",1000)
	writer.move_col(0)
	writer.postcard_registration=Vector2(.025,.025)
	var skewed:Dictionary=writer.action("a",2000)
	var expected := Vector2(-14.,-14.).rotated(-.11)*Vector2(1.,-1.)
	check(Vector2(skewed.dx-nominal.dx,skewed.dy-nominal.dy).is_equal_approx(expected),"grip slip adds once to the existing skew and side registration")

	writer.reset("Letter")
	writer.data.alignment=0.
	writer.postcard_registration=Vector2(.025,.025)
	var letter:Dictionary=writer.action("a",1000)
	check(is_zero_approx(letter.dx) and is_zero_approx(letter.dy),"letter stock keeps the existing ink placement")

	var full := edge_strike(writer,60.)
	for edge in [0.,740.]:
		var direction := -1. if edge == 0. else 1.
		var partial := edge_strike(writer,edge)
		check(partial>0 and partial<full,"Godiva deposits only the part of the letter over the postcard edge")
		check(edge_strike(writer,edge+direction*25.)==0,"Godiva leaves the postcard blank after a bare-platen strike")

	var hilda=load("res://machines/hilda/Hilda.tres")
	var hilda_writer=Writer.new(hilda.load_manifest(),hilda)
	hilda_writer.reset("Postcard")
	hilda_writer.data.alignment=0.
	hilda_writer.postcard_registration=Vector2(.025,.025)
	var hilda_card:Dictionary=hilda_writer.action("a",1000)
	var hilda_offset := .025*float(hilda_writer.PITCH)/.0254
	check(is_equal_approx(hilda_card.dx,-hilda_offset) and is_equal_approx(hilda_card.dy,hilda_offset),"Hilda postcard ink follows its own physical column pitch")
	if failures==0:print("GODIVA_POSTCARD_INK_TEST_OK")
	quit(0 if failures==0 else 1)
