"""Export the blue casting's fine pebbled enamel with the model."""
def apply_case_finish():
    import numpy as np
    width, height = 256, 512
    # The UV repeat spans 5 x 12.8 cm, also the registration of the rear
    # scale atlas. Periodic filtering keeps the embossed finish seamless.
    dx, dy = 5 / width, 12.8 / height
    noise = np.random.default_rng(895).normal(size=(height, width))
    fx = np.fft.rfftfreq(width, d=dx)[None, :]
    fy = np.fft.fftfreq(height, d=dy)[:, None]
    power = np.fft.rfft2(noise)
    field = np.fft.irfft2(power * np.exp(-2*pi*pi*.016**2*(fx*fx + fy*fy)), s=noise.shape, axes=(0,1))
    field *= .0012 / field.std()
    sx = (np.roll(field,1,1)-np.roll(field,-1,1))/(2*dx)
    sy = (np.roll(field,1,0)-np.roll(field,-1,0))/(2*dy)
    norm = np.sqrt(1 + sx*sx + sy*sy)
    rgba = np.stack((.5+.5*sx/norm, .5+.5*sy/norm, .5+.5/norm, np.ones_like(norm)), axis=-1)
    grain = bpy.data.images.new("Serena enamel grain", width, height, alpha=False)
    grain.colorspace_settings.name = 'Non-Color'
    grain.pixels.foreach_set(rgba.astype(np.float32).ravel())
    grain.pack()
    painted = bpy.data.materials["Rear selector scales on blue enamel"]
    for material in (blue, painted):
        tree = material.node_tree
        for node in list(tree.nodes):
            if node.type in ('BUMP', 'TEX_NOISE', 'TEX_COORD'):
                tree.nodes.remove(node)
        tex = tree.nodes.new("ShaderNodeTexImage")
        tex.image = grain
        normals = tree.nodes.new("ShaderNodeNormalMap")
        tree.links.new(tex.outputs["Color"], normals.inputs["Color"])
        tree.links.new(normals.outputs["Normal"], tree.nodes["Principled BSDF"].inputs["Normal"])
    for obj in scene.objects:
        if obj.type != 'MESH' or blue.name not in obj.data.materials:
            continue
        data = obj.data
        uv = data.uv_layers.active or data.uv_layers.new(name="Cast finish")
        for face in data.polygons:
            if data.materials[face.material_index] != blue:
                continue  # Retain the registered printing on the upper rear deck.
            axis = max(range(3), key=lambda i: abs(face.normal[i]))
            a,b = ((1,2),(0,2),(0,1))[axis]
            for idx in face.loop_indices:
                co = data.vertices[data.loops[idx].vertex_index].co
                uv.data[idx].uv = (co[a]/5, co[b]/12.8)

apply_case_finish()
