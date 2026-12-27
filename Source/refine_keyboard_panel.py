"""Fit Godiva's one-piece keyboard surround and tall service keys to the owner photographs.

Godiva-front, -open and -right show a wall under the hood, a shelf holding the
service keys and a second wall behind the number row, all one painted surface
that runs into both cheeks. Dimensions are estimated from those views.
Open 'Godiva - Character key skirts.blend' and pass --output for the result.
"""
import sys
from pathlib import Path
import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))

# (y, z) in model units, from the foot of the number-row wall to the hood hem.
OUTER = [(-.121, .610), (-.128, .698), (-.1265, .705), (-.121, .710), (-.112, .7125),
         (.010, .734), (.020, .739), (.0255, .748), (.027, .786)]
THICK = .006


def part(scene, prefix):
    return next(o for o in scene.objects if o.name == prefix or o.name.startswith(prefix + '.'))


def inner(points):
    out = []
    for i, (y, z) in enumerate(points):
        a, b = points[max(0, i - 1)], points[min(len(points) - 1, i + 1)]
        dy, dz = b[0] - a[0], b[1] - a[1]
        length = (dy * dy + dz * dz) ** .5
        out.append((y + dz / length * THICK, z - dy / length * THICK))
    return out


def sweep():
    xs = [-1.392, -1.38, -1.365, -1.345, -1.32, -1.29, 0., 1.29, 1.32, 1.345, 1.365, 1.38, 1.392]
    ring = OUTER + inner(OUTER)[::-1]
    verts, faces, n = [], [], len(ring)
    for x in xs:
        t = max(0., (abs(x) - 1.29) / .102)
        for y, z in ring:
            # The shelf sweeps up into the cheek. The wall under the hood stays put.
            fade = min(1., max(0., (.018 - y) / .05)) if z > .66 else 0.
            verts.append((x, y, z + .050 * t ** 2.4 * fade))
    for i in range(len(xs) - 1):
        for j in range(n):
            k = (j + 1) % n
            faces.append((i * n + j, i * n + k, (i + 1) * n + k, (i + 1) * n + j))
    faces += [tuple(range(n))[::-1], tuple(range((len(xs) - 1) * n, len(xs) * n))]
    return verts, faces


def box(lo, hi):
    v = [(x, y, z) for z in (lo[2], hi[2]) for x, y in
         ((lo[0], lo[1]), (hi[0], lo[1]), (hi[0], hi[1]), (lo[0], hi[1]))]
    return v, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]


def rounded(cx, y0, y1, half, radius, z0, z1):
    from math import cos, sin, pi
    ring = []
    for px, py, a in ((cx + half - radius, y1 - radius, 0), (cx - half + radius, y1 - radius, 1),
                      (cx - half + radius, y0 + radius, 2), (cx + half - radius, y0 + radius, 3)):
        ring += [(px + radius * cos((a + i / 6) * pi / 2), py + radius * sin((a + i / 6) * pi / 2)) for i in range(7)]
    n = len(ring)
    v = [(x, y, z) for z in (z0, z1) for x, y in ring]
    return v, [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]


def apply(scene):
    root = next(o for o in scene.objects if o.get('accent_machine')).parent
    bridge = part(scene, 'Cast crossmember | behind the number row')
    to_bridge = bridge.matrix_world.inverted() @ root.matrix_world
    material = bridge.data.materials[0]

    def make(name, shape, matrix):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([matrix @ Vector(v) for v in shape[0]], [], shape[1])
        mesh.validate()
        import bmesh
        bm = bmesh.new(); bm.from_mesh(mesh); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh); bm.free()
        return mesh

    caps = [o for o in scene.objects if o.type == 'MESH' and o.name.startswith('Tabulator key | ')]
    assert len(caps) == 6
    inverse = root.matrix_world.inverted()
    cutters = [rounded((inverse @ cap.matrix_world.translation).x, -.119, .013, .0945, .026, .6, .9) for cap in caps]
    # Hidden behind the clear-all key: the jam-release bellcrank and its link.
    cutters.append(box((.415, .005, .60), (.470, .06, .82)))
    # The backspace arm dips under the hood hem here.
    cutters.append(box((-.018, .010, .768), (.008, .06, .82)))

    bridge.data = make('Keyboard surround | wall, shelf and number-row wall', sweep(), to_bridge)
    bridge.data.materials.append(material)
    for polygon in bridge.data.polygons:
        polygon.use_smooth = True
    split = next(m for m in bridge.modifiers if m.type == 'EDGE_SPLIT')
    split.split_angle = .75
    for i, shape in enumerate(cutters):
        cutter = bpy.data.objects.new('Keyboard surround opening %d' % i, make('Surround opening %d' % i, shape, to_bridge))
        scene.collection.objects.link(cutter)
        cutter.matrix_world = bridge.matrix_world
        cut = bridge.modifiers.new('Opening %d' % i, 'BOOLEAN')
        cut.operation, cut.solver, cut.object = 'DIFFERENCE', 'EXACT', cutter
        bridge.modifiers.move(len(bridge.modifiers) - 1, i)
    bpy.context.view_layer.update()
    built = bpy.data.meshes.new_from_object(bridge.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    assert len(built.polygons) > 100
    bridge.modifiers.clear()
    bridge.data = built
    for o in [o for o in scene.objects if o.name.startswith('Keyboard surround opening')]:
        bpy.data.objects.remove(o)
    bridge['one_piece_surround'] = True

    # Carry the skirts down through the shelf. Finger tops and legends stay put.
    skirt = caps[0].data.copy()
    for v in skirt.vertices:
        depth = min(1., max(0., (-v.co.z - .041) / .098))
        v.co.z -= .040 * depth
        if v.co.y < 0:
            v.co.y += .004 * depth
    skirt.update()
    for cap in caps:
        cap.data = skirt

    # The hood tongues drop behind the new wall.
    for side in ('Left', 'Right'):
        tongue = part(scene, side + ' | hood retainer tongue')
        mesh = tongue.data.copy()
        matrix = inverse @ tongue.matrix_world
        points = [matrix @ v.co for v in mesh.vertices]
        low, high = min(p.z for p in points), max(p.z for p in points)
        for v, p in zip(mesh.vertices, points):
            p.y += .076
            p.z = .762 + (p.z - low) * (high - .762) / (high - low)
            v.co = matrix.inverted() @ p
        mesh.update()
        tongue.data = mesh


    # The folded guide strip belongs behind the number-row wall, below the caps.
    strip = part(scene, 'Service key guide | folded chassis strip')
    matrix = inverse @ strip.matrix_world
    for v in strip.data.vertices:
        p = matrix @ v.co
        p.y = -.113 + (p.y + .132) * .6
        p.z -= .036
        v.co = matrix.inverted() @ p
    strip.data.update()


if __name__ == '__main__':
    apply(bpy.context.scene)
    output = Path(sys.argv[sys.argv.index('--output') + 1])
    bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True, relative_remap=False)
    print('PANEL_SAVED')
