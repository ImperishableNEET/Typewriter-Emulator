"""Print onto the shaped rear casting so markings follow its rollover."""
def apply_rear_scales():
    bm = bmesh.new()
    bm.from_mesh(rear.data)
    # One split lets the left and right ends use separate regions of the atlas.
    bmesh.ops.bisect_plane(bm, geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                           plane_co=(0,0,0), plane_no=(1,0,0), dist=.00001)
    bm.to_mesh(rear.data)
    bm.free()
    rear.data.update()
    paint = blue.copy()
    paint.name = "Rear selector scales on blue enamel"
    tex = paint.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(Path(__file__).with_name("rear-scales.png")))
    tex.image.pack()
    tex.extension = 'EXTEND'
    paint.node_tree.links.new(tex.outputs["Color"], paint.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])
    rear.data.materials.append(paint)
    uv = rear.data.uv_layers.active or rear.data.uv_layers.new(name="Enamel printing")
    for face in rear.data.polygons:
        if face.normal.z < .5 or face.center.y < 12.70 or abs(face.center.x) < 19.7:
            continue
        left = face.center.x < 0
        face.material_index = len(rear.data.materials)-1
        for idx in face.loop_indices:
            x,y,_ = rear.data.vertices[rear.data.loops[idx].vertex_index].co
            uv.data[idx].uv = ((x+24.7 if left else x-19.7)/5,
                               ((y-12.4)/6.4 + int(left))/2)

apply_rear_scales()
