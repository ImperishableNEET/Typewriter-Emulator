"""Serena's molded key legends.

The rectified outlines in key_inlays.json use 0.001 cm units in each
keytop's flat local plane (+Y toward the platen). The owner's close-up
1000162746 supplies the shapes, alternate marks and function labels.
The alphabet, digits and function lettering use reconstructed master forms
with shared cap heights, stroke weights and counters across the keyboard.
"""

def build_key_legends():
    outlines = json.loads(Path(__file__).with_name("key_inlays.json").read_text())
    for key_name in ["SpaceKey", *dict.fromkeys(name.split("_")[0] if name.startswith(
            ("TabRocker_", "PowerSwitch_")) else name for name in outlines)]:
        cap = bpy.data.objects["Serena" + key_name]
        for obj in list(cap.children):
            if obj.type == 'FONT' or obj.name.startswith("Correcting key inlay"):
                bpy.data.objects.remove(obj, do_unlink=True)

    for name, loops in outlines.items():
        key_name = name.split("_")[0] if name.startswith(("TabRocker_", "PowerSwitch_")) else name
        cap = bpy.data.objects["Serena" + key_name]
        title = "Inlaid legend " + name
        drawing = bpy.data.curves.new(title, 'CURVE')
        drawing.dimensions = '2D'
        drawing.fill_mode = 'BOTH'
        for loop in loops:
            spline = drawing.splines.new('POLY')
            spline.points.add(len(loop)//2 - 1)
            for point, x, y in zip(spline.points, loop[::2], loop[1::2]):
                point.co = (x / 1000, y / 1000, 0, 1)
            spline.use_cyclic_u = True
        # Tessellate the planar inlay, preserving the holes in the counters.
        lettering = bpy.data.objects.new(title, drawing)
        cap.users_collection[0].objects.link(lettering)
        lettering.parent = cap
        lettering.location.z = .628
        if name in ("LeftShiftKey", "RightShiftKey", "LockKey"):
            pad = next(obj for obj in cap.children if obj.name.startswith("Raised finger pad"))
            lettering.location.x = pad.location.x
            lettering.location.z = .648
        elif name == "ReturnKey":
            lettering.location.x = .43
        elif name.startswith(("TabRocker_", "PowerSwitch_")):
            lettering.location.y = 1.78 if name.endswith(("_CLR", "_ON")) else -1.78
        evaluated = lettering.evaluated_get(bpy.context.evaluated_depsgraph_get())
        solid = bpy.data.meshes.new_from_object(evaluated)
        solid.materials.append(ivory)
        molded = bpy.data.objects.new(title + " mesh", solid)
        cap.users_collection[0].objects.link(molded)
        molded.parent = cap
        molded.location = lettering.location
        bpy.data.objects.remove(lettering, do_unlink=True)
        bpy.data.curves.remove(drawing)

build_key_legends()
