"""Build Serena in Blender 5, in background mode with --python build_serena.py.

Pass -- --preview to also render the two inspection poses. Coordinates are cm.
The silhouette uses the comparative case dimensions in References/Serena.
"""
from math import atan2, cos, sin, pi, radians
from pathlib import Path
import sys
import json
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = .01
bpy.context.preferences.filepaths.save_version = 0


def group(name):
    global collection
    collection = bpy.data.collections.new(name)
    scene.collection.children.link(collection)


def finish(obj, name, material=None, bevel=0):
    obj.name = name
    for old in list(obj.users_collection):
        old.objects.unlink(obj)
    collection.objects.link(obj)
    if material:
        obj.data.materials.append(material)
    if bevel:
        edge = obj.modifiers.new("Cast or molded edges", 'BEVEL')
        edge.width = bevel
        edge.segments = 3
        normal = obj.modifiers.new("Broad face normals", 'WEIGHTED_NORMAL')
        normal.keep_sharp = True
    return obj


def mat(name, color, metallic=0, rough=.45):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    shader = m.node_tree.nodes.get("Principled BSDF")
    for key, value in (("Base Color", (*color, 1)), ("Metallic", metallic), ("Roughness", rough)):
        shader.inputs[key].default_value = value
    return m


blue = mat("Blue hammered enamel", (.078, .145, .242), .22)
noise = blue.node_tree.nodes.new("ShaderNodeTexNoise")
coords = blue.node_tree.nodes.new("ShaderNodeTexCoord")
blue.node_tree.links.new(coords.outputs["Object"], noise.inputs["Vector"])
noise.inputs["Scale"].default_value = 22
bump = blue.node_tree.nodes.new("ShaderNodeBump")
bump.inputs["Strength"].default_value = .18
bump.inputs["Distance"].default_value = .014
blue.node_tree.links.new(noise.outputs["Fac"], bump.inputs["Height"])
blue.node_tree.links.new(bump.outputs["Normal"], blue.node_tree.nodes.get("Principled BSDF").inputs["Normal"])
black = mat("Charcoal casting", (.022,.024,.025), .35)
rubber = mat("Graphite rubber", (.012,.013,.014), 0, .79)
keys = mat("Black key plastic", (.015,.014,.014), .08, .34)
ivory = mat("Warm ivory legends", (.88,.81,.66))
steel = mat("Nickel steel", (.53,.55,.56), .83,.26)
alloy = mat("Carrier alloy", (.28,.30,.31), .65)
orange = mat("Orange spool hubs", (.85,.16,.025))
gold = mat("Ochre service sticker", (.75,.49,.12))
felt = mat("Bonnet acoustic lining", (.075,.062,.047),0,.94)


def mesh(name, verts, faces, material, bevel=0):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(data)
    bm.free()
    return finish(bpy.data.objects.new(name, data), name, material, bevel)


def box(name, xyz, dims, material, bevel=.06):
    x,y,z = (v/2 for v in dims)
    verts = [(i*x,j*y,k*z) for k in (-1,1) for j in (-1,1) for i in (-1,1)]
    faces = [(0,1,3,2),(4,5,7,6),(0,1,5,4),(2,3,7,6),(0,2,6,4),(1,3,7,5)]
    o = mesh(name,verts,faces,material,bevel)
    o.location = xyz
    return o


def section(name, x1, x2, outline, material, bevel=.13):
    n = len(outline)
    verts = [(x,y,z) for x in (x1,x2) for y,z in outline]
    faces = [tuple(range(n)),tuple(range(n,2*n))]
    faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    return mesh(name,verts,faces,material,bevel)


def shaft(name, xyz, radius, length, material, axis='X', flutes=0):
    n = flutes*2 if flutes else 64
    verts = []
    for h in (-length/2,length/2):
        for i in range(n):
            r = radius*(.966 if flutes and i%2 else 1)
            a = 2*pi*i/n
            u,v = r*cos(a),r*sin(a)
            verts.append((h,u,v) if axis=='X' else (u,v,h))
    faces = [tuple(range(n)),tuple(range(n,2*n))]
    faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    o = mesh(name,verts,faces,material,min(.045,radius/5,length/5))
    o.location = xyz
    return o


def empty(name, xyz):
    o = finish(bpy.data.objects.new(name,None),name)
    o.empty_display_size = 1
    o.location = xyz
    return o


def attach(o, parent):
    o.parent = parent
    o.location -= parent.location
    return o


def legend(body, xyz, size, material=ivory, tilt=0):
    data = bpy.data.curves.new("Inlaid text", 'FONT')
    data.body = body
    data.align_x = 'CENTER'
    data.align_y = 'CENTER'
    data.size = size
    data.space_line = .83
    o = finish(bpy.data.objects.new("Legend", data), "Legend • "+body.replace("\n"," "), material)
    o.location = xyz
    o.rotation_euler.x = tilt
    return o


group("01 • Lower case and keyboard surround")
pan = empty("SerenaBottomPan",(0,0,0))
shell = empty("SerenaCaseShell",(0,0,0))
floor = box("Inset black bottom pan",(0,0,1.1),(43.3,32.9,1.5),black,.42)
attach(floor,pan)
# The owner side view (1000162732) shows one uninterrupted wall from the
# keyboard apron to the platen knob and rear control bank. Loft the whole
# casting before cutting the key and bonnet wells so there are no butt seams.
rear_crest = (16.85, 16.14)
rear_shoulder = (18.7, 12.2)
profile = [(-18.62, 2.1), (-19.20, 4.8), (-4.14, 7.9),
           (-4.09, 11.7), (-1.80, 14.60), (9.4, 16.30),
           (12.7, 16.0), rear_crest, rear_shoulder, (18.50, 2.1)]
stations = (-1, -.98, -.94, -.85, -.65, -.35, 0, .35, .65, .85, .94, .98, 1)
vertices = []
for u in stations:
    for i, (y, z) in enumerate(profile):
        # The nose bows gently across the keyboard. In side elevation the
        # foot of the wall is inset below the widest part of the enamel.
        if i in (0, 1):
            y += .92 * u**4
        if i in (8, 9):
            y -= .19 * u**6
        width = 24.64 - .047 * max(0, 13.75 - z)
        vertices.append((u * width, y, z))
n = len(profile)
faces = [tuple(range(n)), tuple(range(len(vertices)-n, len(vertices)))]
for row in range(len(stations)-1):
    for i in range(n):
        j = (i+1) % n
        a, b = row*n, (row+1)*n
        faces.append((a+i, a+j, b+j, b+i))
casting = mesh("Continuous enamel cabinet", vertices, faces, blue)
bm = bmesh.new()
bm.from_mesh(casting.data)
underside = [f for f in bm.faces if all(abs(v.co.z-2.1)<.001 for v in f.verts)]
bmesh.ops.delete(bm, geom=underside, context='FACES')
bm.to_mesh(casting.data)
bm.free()
bpy.context.view_layer.objects.active = casting
roll = casting.modifiers.new("Cast perimeter radii", 'BEVEL')
roll.width = .43
roll.segments = 8
roll.angle_limit = radians(10)
bpy.ops.object.modifier_apply(modifier=roll.name)
wall = casting.modifiers.new("Open underside and enamel return lip", 'SOLIDIFY')
wall.thickness = .27
wall.offset = -1
wall.use_even_offset = True
bpy.ops.object.modifier_apply(modifier=wall.name)
for face in casting.data.polygons:
    face.use_smooth = True
attach(casting, shell)
rear = casting

def cut(o,name,xyz,dims):
    cutter = box(name,xyz,dims,None,0)
    trim(o, cutter, name)


def trim(o, cutter, name, operation="DIFFERENCE"):
    mod = o.modifiers.new(name,'BOOLEAN')
    mod.object = cutter
    mod.operation = operation
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_move_to_index(modifier=mod.name,index=0)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter,do_unlink=True)


# Trace the joint on 1000162732. The bonnet widens toward the spindle,
# jogs outward over the flank, and hooks down on either side of the knob.
# Cutting both parts from one casting keeps curvature continuous at the joint.
def bonnet_blank(clearance):
    c = clearance
    right = [(20.34+c,-5), (22.94+c,4.26-c), (26,4.26-c),
             (26,12.58+c), (18.13-c,12.58+c), (18.13-c,2.45+c)]
    outline = right + [(-x,y) for x,y in reversed(right)]
    n = len(outline)
    verts = [(x,y,z) for z in (11.15-c,22) for x,y in outline]
    faces = [tuple(range(n)), tuple(range(n,2*n))]
    faces.extend((i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n))
    blank = mesh("Temporary bonnet plan",verts,faces,None)
    # Lower edge of both side tabs follows the broad trapezoid above the axle.
    # Limit this elevation cut to the vertical flank. Across the crown
    # the wing remains continuous from the badge rail to the rear hinge.
    under = [(4.12-c,10),(12.77+c,10),(12.77+c,16.04-c),
             (12.58+c,16.02-c),(10.38+c,13.95-c),(6.35-c,13.95-c),
             (4.26-c,15.40-c),(4.12-c,15.40-c)]
    for lo,hi in ((-27,-24.13-c),(24.13+c,27)):
        trim(blank, section("Temporary tab undercut",lo,hi,under,None,0),
             "Spindle wing undercut")
    return blank

bonnet = casting.copy()
bonnet.data = casting.data.copy()
collection.objects.link(bonnet)
bonnet.parent = None
bonnet.name = "Cast ribbon bonnet and spindle wings"
trim(bonnet, bonnet_blank(0), "Bonnet perimeter", "INTERSECT")
trim(casting, bonnet_blank(.095), "Bonnet parting line")
# One open bonnet/platen well retains the photographed narrow join against
# the hinged cover. The later service module extends the paper-table opening.
cut(casting, "Bonnet and platen well", (0,4.25,15.1), (40.9,16.90,14.2))
for x,y,w,d in [(0,-11,28.5,8.7),(0,-16.4,18.2,2.4),(-15.5,-12.25,1.85,5.1),
                 (15.5,-12.25,1.85,5.1),(-15.5,-7.7,1.9,2),(15.5,-7.7,1.9,2),(13.3,-16.4,2,2.3)]:
    cut(casting,"Cast keyboard aperture",(x,y,6),(w,d,14))
tray = box("Key well",(0,-11.7,4.5),(34,13.8,.25),black,.18)
tray.rotation_euler.x = .19
for sign in (-1,1):
    for x in (21.6,23.1):
        cut(rear,"Rear lever slot",(sign*x,14.5,15.6),(.64,3.1,3))
        box("Recessed lever bed",(sign*x,14.5,15.05),(.59,3,.3),black,.05)
        if sign == -1 and x == 23.1:
            selector = empty("SerenaPitchSelector",(-x,14.5,14.99))
            attach(box("Pitch selector handle",(-x,13.85,15.87),(.34,.57,1.27),steel,.08),selector)
        elif sign == 1:
            is_spacing = x == 21.6
            name = "SerenaLineSpacingSelector" if is_spacing else "SerenaPaperRelease"
            lever = empty(name,(x,14.5,14.65))
            tip_y = 13.80 if is_spacing else 15.03
            attach(box("Stamped selector blade",(x,tip_y,15.87),(.34,.53,1.60),steel,.08),lever)
        else:
            box("Selector lever",(sign*x,14.25,15.85),(.34,.64,.74),steel,.08)
    for y in (-14,14):
        attach(shaft("Rubber foot",(sign*19,y,.45),1.35,.8,rubber,'Z'),pan)

# The separate line finder lies ahead of the rear control pair on the right cheek.
cut(bonnet,"Line finder slot",(23.10,8.20,16.1),(.68,2.48,2.6))
# Dual-pitch machines carry the half-backspace lever in the matching left slot.
# IBM operating instructions, printed p. 15. Owner photos 1000162730 and 1000162731.
cut(bonnet,"Half backspace slot",(-23.10,8.20,16.1),(.68,2.48,2.6))
rim = casting.modifiers.new("Broken aperture edges", 'BEVEL')
rim.width = .045
rim.segments = 3
rim.angle_limit = radians(34)
normal = casting.modifiers.new("Cast surface normals", 'WEIGHTED_NORMAL')
normal.keep_sharp = True
box("Line finder slot bed",(23.10,8.20,15.14),(.62,2.44,.24),black)
finder=empty("SerenaLineFinder",(23.10,8.20,14.83))
attach(box("Line finder blade",(23.10,8.47,16.13),(.36,.54,1.35),steel,.08),finder)
box("Line finder slot bed left",(-23.10,8.20,15.14),(.62,2.44,.24),black)
half=empty("SerenaHalfBackspace",(-23.10,8.20,14.83))
attach(box("Half backspace blade",(-23.10,8.47,16.13),(.36,.54,1.35),steel,.08),half)

group("02 • Hinged ribbon cover")
pivot = empty("SerenaCover",(0,12.65,16.06))
def hood(o):
    return attach(o,pivot)
finish(bonnet, bonnet.name, bevel=.04)
hood(bonnet)
for sign in (-1,1):
    hood(shaft("Cover hinge pin",(sign*19.15,12.65,16.06),.16,1.2,steel))
hood(box("Sound damping panel",(0,.2,14.31),(34.9,3.6,.22),felt,.12)).rotation_euler.x=.15
# The local service sticker is separate from IBM's light maker plate. Only
# The matching typewriter-service directory resolves the partly covered sticker.
service_rule = mat("Brick red service-label rule", (.33,.042,.019),0,.65)
def bonnet_badge_part(obj, x, y, height):
    obj.location = (x, .05+y*cos(.15)-height*sin(.15), 14.91+y*sin(.15)+height*cos(.15))
    obj.rotation_euler.x = .15
    return hood(obj)

bonnet_badge_part(box("Service label",(0,0,0),(5.9,1.72,.07),gold,.06),11.6,0,0)
bonnet_badge_part(box("Service label rule",(0,0,0),(5.76,.09,.012),service_rule,.005),11.6,.02,.044)
bonnet_badge_part(legend("NEW BEDFORD OFFICE",(0,0,0),.29,black),11.60,.57,.043)
bonnet_badge_part(legend("MACHINE CO.",(0,0,0),.29,black),11.60,.30,.043)
bonnet_badge_part(legend("358 COURT STREET",(0,0,0),.17,black),11.60,-.22,.043)
bonnet_badge_part(legend("NEW BEDFORD, MA 02740",(0,0,0),.17,black),11.60,-.41,.043)
bonnet_badge_part(legend("(508) 992-9098",(0,0,0),.18,black),11.60,-.61,.043)
# One printed surface and a perimeter bevel. A second silver slab under
# the artwork caused a diagonal highlight as the free camera orbited.
def make_jewel():
    rings = [(1.87, 1.83, -.025), (1.87, 1.83, .025), (1.795, 1.755, .048)]
    verts = [(u*w*.5, v*h*.5, z) for w,h,z in rings
             for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    faces = [(3,2,1,0)]
    for ring in (0,4):
        for i in range(4):
            j = (i+1)%4
            faces.append((ring+i,ring+j,ring+j+4,ring+i+4))
    faces.append((8,9,10,11))
    obj = mesh("Maker plate rim", verts, faces, steel)
    face_mat = mat("Maker jewel printed satin silver",(.66,.66,.62),.22,.55)
    tex = face_mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(Path(__file__).with_name("maker-jewel.png")))
    tex.image.pack()
    face_mat.node_tree.links.new(tex.outputs["Color"], face_mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])
    obj.data.materials.append(face_mat)
    uv = obj.data.uv_layers.new(name="Printed jewel")
    for face in obj.data.polygons:
        if min(face.vertices) == 8:
            face.material_index = 1
            for idx in face.loop_indices:
                x,y,_ = obj.data.vertices[obj.data.loops[idx].vertex_index].co
                uv.data[idx].uv = (x/1.795+.5, y/1.755+.5)
    return obj

bonnet_badge_part(make_jewel(),16,0,0)

group("03 • Keyboard")
def key(name, x, y, w=1.85, d=1.85, lines=None, size=.50):
    z = 5.16+(y+19.2)*.205
    # The outside arm of Tab and Return reaches into the preceding row.
    # The operating instructions (printed p. 8) show both stepped profiles.
    def outline(inset):
        a, b = w/2-inset, d/2-inset
        if name == "TAB":
            edge = -.10-inset
            return [(-a,-b),(a,-b),(a,b),(edge,b),(edge,b+1.96),(-a,b+1.96)]
        if name == "RETURN":
            # EXP occupies the upper row up to x=14.05 cm.
            edge, outer = 1.47+inset, 2.35-inset
            return [(-a,-b),(outer,-b),(outer,b+1.96),(edge,b+1.96),(edge,b),(-a,b)]
        return [(-a,-b),(a,-b),(a,b),(-a,b)]
    raised_pad = name in ("LOCK", "SHIFT")
    top = .37 if raised_pad else .62
    rings = [outline(inset) for inset in (0,.035,.22)]
    n = len(rings[0])
    v = [(px,py,h) for ring,h in zip(rings,(-.6,.05,top)) for px,py in ring]
    faces = [tuple(range(n)),tuple(range(2*n,3*n))]
    for base in (0,n):
        for i in range(n):
            a, b = base+i, base+(i+1)%n
            faces.append((a,b,b+n,a+n))
    o = mesh("Key • "+name,v,faces,keys,.12)
    o.location = (x,y,z)
    o.rotation_euler.x=.11
    ins = legend(lines or name,(0,0,.64),size)
    ins.parent=o
    if raised_pad:
        pad_w = 1.77 if name == "LOCK" else 2.12
        offset = (-1 if x<0 else 1) * (.36 if name == "LOCK" else .44)
        pad = box("Raised finger pad",(offset,0,.48),(pad_w,d-.29,.32),keys,.15)
        pad.parent = o
        ins.location.x = offset
        ins.location.z = .652
    if name in ("CLR\n\n\nSET", "ON\n\n\nOFF"):
        upper,lower = name.split("\n")[0],name.split("\n")[-1]
        ins.data.body = upper
        ins.location.y = d/2-.62
        other = legend(lower,(0,-d/2+.62,.64),size)
        other.parent = o
    return o


rows = [
    (-7.82,-11.55,["!\n1","@\n2","#\n3","$\n4","%\n5","¢\n6","&\n7","*\n8","(\n9",")\n0","_\n-","+\n="]),
    (-9.98,-10.6,list("QWERTYUIOP")+["¼\n½"]),
    (-12.10,-10.0,list("ASDFGHJKL")+[":\n;","″\n′"]),
    (-14.23,-9.0,list("ZXCVBNM")+[",",".","?\n/"])
]
print_key_index = 0
for y,start,labels in rows:
    for i,label in enumerate(labels):
        cap = key(label.replace("\n"," "),start+i*1.94,y,lines=label,size=.94 if len(label)==1 else .68)
        cap.name = f"SerenaPrintKey_{print_key_index:02d}"
        print_key_index += 1
for name,x,y,w in [("BACK\nSPACE",12.95,-7.82,2.45),("TAB",-12.93,-9.98,2.35),("EXP",12.8,-9.98,2.5),
                   ("LOCK",-12.4,-12.1,3.12),("RETURN",12.65,-12.1,2.85),("SHIFT",-12,-14.23,4.25),
                   ("SHIFT",11.85,-14.23,4.34),("MAR\nREL",-15.5,-7.75,1.65),("INDEX",15.5,-7.75,1.65),
                   ("⌫",13.3,-16.4,1.78)]:
    cap = key(name,x,y,w,lines=" " if name=="⌫" else name,size=.41 if len(name)>2 else .65)
    if name in ("TAB","EXP","MAR\nREL"):
        cap.name={"TAB":"SerenaTabKey","EXP":"SerenaExpressKey","MAR\nREL":"SerenaMarginReleaseKey"}[name]
    if name == "SHIFT":
        cap.name = "SerenaLeftShiftKey" if x < 0 else "SerenaRightShiftKey"
    if name == "LOCK":
        cap.name = "SerenaLockKey"
    if name=="BACK\nSPACE":
        cap.name="SerenaBackspaceKey"
    if name in ("RETURN","INDEX"):
        cap.name = "Serena" + name.title() + "Key"
    if name=="⌫":
        cap.name="SerenaCorrectionKey"
        # Owner photograph: X inside a left-pointed enclosure.
        outline=[(-.56,0),(-.27,.27),(.50,.27),(.50,-.27),(-.27,-.27),(-.56,0)]
        for a,b in list(zip(outline,outline[1:]))+[((-.14,-.16),(.20,.16)),((-.14,.16),(.20,-.16))]:
            av,bv=Vector((*a,0)),Vector((*b,0))
            stroke=box("Correcting key inlay",(av+bv)/2,((bv-av).length,.048,.018),ivory,.007)
            stroke.parent=cap
            stroke.location.z=.637
            stroke.rotation_euler.z=(bv-av).to_2d().angle_signed(Vector((1,0)))
key("Space",0,-16.4,17.8,2.08," ").name="SerenaSpaceKey"
for x,label in [(-15.5,"CLR\n\n\nSET"),(15.5,"ON\n\n\nOFF")]:
    rocker=key(label,x,-12.25,1.62,4.8,label,.46)
    if x<0:
        rocker.name="SerenaTabRocker"
    else:
        rocker.name="SerenaPowerSwitch"

group("04 • Fixed paper transport and scales")
feed = empty("SerenaPlatenFeed",(0,8.7,13.75))
attach(shaft("Platen shaft",(0,8.7,13.75),.53,50.1,steel),feed)
attach(shaft("SerenaPlaten",(0,8.7,13.75),1.87,39.8,rubber),feed)
bail_y = 8.7 - (1.878+.43)*cos(.85)
bail_z = 13.75 + (1.878+.43)*sin(.85)
bail = empty("SerenaPaperBail",(0,6.37,13.24))
for sign in (-1,1):
    knob_parent = empty("SerenaVariableKnob" if sign < 0 else "SerenaRightPlatenKnob",(sign*25,8.7,13.75))
    if sign < 0:
        from runpy import run_path
        platen_knob = run_path(str(Path(__file__).with_name("platen_knobs.py")))["platen_knob"]
    attach(platen_knob(mesh,sign,keys),knob_parent)
    attach(shaft("Knob end inset",(sign*25.77,8.7,13.75),1.95,.09,keys),knob_parent)
    attach(knob_parent,feed)
    box("Platen bearing carrier",(sign*19.84,8.7,11.6),(.7,3.4,3.7),alloy,.20)
    latch = empty("SerenaPlatenLatch"+("Left" if sign<0 else "Right"),(sign*19.97,8.95,13.13))
    # Fig.6, PDF p.158. Depressing the rear paddle lifts the forward hook.
    x=sign*19.97
    attach(section("Platen retaining hook",x-.13,x+.13,
        [(8.26,13.77),(8.19,14.12),(8.59,14.39),(8.94,14.28),
         (9.21,13.48),(10.58,13.52),(10.66,13.23),(9.14,13.01),
         (8.82,13.21),(8.63,13.94)],steel,.04),latch)
    attach(shaft("Retainer pivot pin",(x,8.95,13.13),.15,.46,alloy),latch)
    attach(box("Rear latch paddle",(x,10.51,13.43),(.51,.58,.20),keys,.05),latch)
    x=sign*19.2
    arm=section("Paper bail support arm",x-.18,x+.18,
        [(6.16,13.19),(6.55,13.13),(bail_y+.29,bail_z+.62),
         (bail_y-.06,bail_z+.78),(bail_y-.24,bail_z+.05)],steel,.07)
    attach(arm,bail)
    # Upright grip visible beside each outer roller in owner image 1000162731.
    grip=section("Paper bail support arm grip",x-.32,x+.32,
        [(bail_y-.15,bail_z+.26),(bail_y+.09,bail_z+.26),
         (bail_y-.26,bail_z+1.64),(bail_y-.48,bail_z+1.64)],steel,.055)
    attach(grip,bail)
attach(shaft("Paper bail rod",(0,bail_y,bail_z),.13,38.8,steel),bail)
for x,side in ((-14.1,"Left"),(11.6,"Right")):
    roll=empty("SerenaBailRoller"+side,(x,bail_y,bail_z))
    attach(shaft("Bail pressure roller",(x,bail_y,bail_z),.43,1.8,rubber),roll)
    for offset in (-.99,.99):
        attach(shaft("Bail roller collar",(x+offset,bail_y,bail_z),.32,.16,steel),roll)
    attach(roll,bail)
# IBM adjustment parts manual, printed p.88: two feed rolls below the platen.
# Distances and contact angles are reconstructed; each axle clears the platen
# when the release linkage lowers the roller carriage.
# Stamped curved guide with clearance windows around both sets of rollers.
deflector=empty("SerenaPaperDeflector",(0,8.7,11.8))
def guide_strip(left,right,start,end):
    angles=[start+(end-start)*i/10 for i in range(11)]
    outline=[(8.7+r*sin(a),13.75-r*cos(a))
             for r,arc in ((2.04,angles),(2.12,reversed(angles))) for a in arc]
    attach(section("Deflector formed sheet",left,right,outline,alloy,.012),deflector)

last=-19.3
for center in (-15.2,-6.8,6.8,15.2):
    guide_strip(last,center-2.2,-1.25,1.77)
    for start,end in ((-1.25,-.82),(-.26,.26),(.82,1.77)):
        guide_strip(center-2.2,center+2.2,start,end)
    last=center+2.2
guide_strip(last,19.3,-1.25,1.77)
release=empty("SerenaFeedRollRelease",(0,8.7,11.68))
for angle,side in ((-.54,"Front"),(.54,"Rear")):
    y=8.7+2.42*sin(angle)
    z=13.75-2.42*cos(angle)
    roll=empty("SerenaFeedRoll"+side,(0,y,z))
    attach(shaft("Feed roll axle",(0,y,z),.14,38.3,steel),roll)
    for x in (-15.2,-6.8,6.8,15.2):
        attach(shaft("Rubber feed roll",(x,y,z),.55,4.1,rubber),roll)
    attach(roll,release)
box("Paper guide and rear scale",(0,11.75,14.87),(39.1,.40,2.45),black,.1)
scale = box("Dual pitch margin scale",(0,-4.20,10.78),(39.4,.14,1.52),keys,.08)
scale.location.z -= .55
# Two independently spaced ruler rows. The narrow strokes form a single editable mesh.
def ruler(name,y,z,step,count,parent=None):
    verts,faces=[],[]
    for i in range(count+1):
        x=(i-count/2)*step
        length=.23 if i%5 else .37
        k=len(verts)
        verts.extend([(x+dx,y,z+dz) for dx,dz in [(-.012,0),(.012,0),(.012,length),(-.012,length)]])
        faces.append((k,k+1,k+2,k+3))
        if i%5==0:
            o=legend(str(i),(x,y-.008,z-.14),.27,ivory,pi/2)
            if parent: attach(o,parent)
    o=mesh(name,verts,faces,ivory)
    if parent: attach(o,parent)


ruler("10-pitch graduations",-4.281,10.40,.254,130)
ruler("12-pitch graduations",-4.281,9.78,2.54/12,156)
ruler("Paper guide graduations",11.54,15.25,.254,130)
margin_rack=empty("SerenaMarginRack",(0,-4.04,9.07))
attach(shaft("Margin rack pivot",(0,-4.04,9.07),.14,38.2,steel),margin_rack)
attach(box("Margin stop rail",(0,-4.42,9.19),(37.8,.65,.20),alloy,.04),margin_rack)
for x,side in ((-14.8,"Left"),(14.8,"Right")):
    stop=empty("Serena"+side+"MarginStop",(x,-4.47,9.58))
    attach(box("Sliding margin stop",(x,-4.47,9.58),(.52,.58,.98),steel,.08),stop)
    attach(box("Margin setting finger grip",(x,-4.80,9.72),(.67,.51,.32),keys,.07),stop)
    attach(stop,margin_rack)

group("05 • Carrier rails and mechanism")
for y,z,r in [(1,8.6,.43),(5.7,9.6,.42),(-1.4,8,.23)]:
    shaft("Carrier guide shaft",(0,y,z),r,40.5,steel)
for x in (-19.8,19.8):
    box("Frame end bracket",(x,3.0,7.7),(.85,12.8,3.8),alloy,.25)
box("Frame bed",(0,5.4,4.9),(40,15,.7),black,.32)
for x in (-18.9,18.9):
    box("Inner side frame",(x,3.0,8.25),(1,13.8,1.3),alloy,.15)
    for y in (-2.2,1,4.2,7.4):
        shaft("Frame fastener",(x,y,8.98),.21,.15,steel,'Z')
for y,z in [(-2.7,7.1),(7.7,8.0)]:
    shaft("Mechanism cross shaft",(0,y,z),.30,38.2,alloy)
cycle_shaft = empty("SerenaCycleShaft",(0,3.5,7.8))
attach(shaft("Cycle shaft steel spindle",(0,3.5,7.8),.30,38.2,alloy),cycle_shaft)
for x in (-16.8,-14.6,15.8):
    attach(shaft("Drive collar",(x,3.5,7.8),.95,.55,black,flutes=24),cycle_shaft)
# Opposed cam lobes allow a working stroke at each half revolution. Cam
# silhouette and axial stations are illustrative pending internal measurements.
for x,phase in ((-6.55,.20),(5.75,1.0)):
    outline=[]
    for i in range(72):
        angle=2*pi*i/72
        radius=.86+.23*cos(2*(angle-phase))
        outline.append((3.5+radius*cos(angle),7.8+radius*sin(angle)))
    attach(section("Cycle cam",x-.18,x+.18,outline,steel,.025),cycle_shaft)
    attach(shaft("Cam hub locking screw",(x+.21,3.91,7.8),.13,.12,black),cycle_shaft)
tab_rack=empty("SerenaTabRack",(0,-2.65,8.10))
attach(box("Tab rack beam",(0,-2.65,8.10),(37.4,.45,.35),steel),tab_rack)
# Each stamped blade pivots on the common shaft. A shared mesh keeps the
# 157 addressable operating positions inexpensive to import and draw.
outline=[(-.23,-.15),(-.23,.41),(-.16,.58),(.07,.52),(.21,.26),(.23,-.11),(.11,-.22),(-.12,-.22)]
verts=[(dx,y,z) for dx in (-.035,.035) for y,z in outline]
n=len(outline)
faces=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
faces.extend([(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)])
blade_template=mesh("SerenaTabBlade000",verts,faces,alloy)
for i in range(157):
    blade=blade_template if i==0 else finish(bpy.data.objects.new("Tab blade",blade_template.data),f"SerenaTabBlade{i:03d}")
    blade.parent=tab_rack
    blade.location=((i-78)*2.54/12,0,0)
carrier = empty("SerenaCarrier", (-5, 0, 0))
# The mechanism is designed in carrier coordinates. Localize each design
# point against its parent's design origin so joints can be nested freely.
origins = {carrier: Vector((0,0,0))}
def mounted(obj, parent):
    origin = obj.location.copy()
    obj.parent = parent
    obj.location = origin - origins[parent]
    origins[obj] = origin
    return obj

def joint(name, xyz, parent=carrier):
    return mounted(empty(name, xyz), parent)

def beam(name, a, b, width, depth, material, parent):
    a,b = Vector(a),Vector(b)
    obj = box(name,(a+b)/2,(width,depth,(b-a).length),material,min(width,depth)*.15)
    obj.rotation_euler = (b-a).to_track_quat('Z','Y').to_euler()
    return mounted(obj,parent)

def ring(name, pos, major, minor, material, parent):
    bpy.ops.mesh.primitive_torus_add(major_segments=48, minor_segments=8,
        location=pos, major_radius=major, minor_radius=minor)
    return mounted(finish(bpy.context.object,name,material),parent)

# Correcting cardholder and mounting bracket, IBM parts chart printed p.64.
cardholder=joint("SerenaCorrectingCardholder",(0,6.62,13.5))
guide_plastic = mat("Clear cardholder plastic", (.79,.83,.80), 0, .23)
guide_plastic.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = .22
guide_plastic.diffuse_color = (.79,.83,.80,.22)
guide_red = mat("Red guide rulings",(.62,.022,.014),0,.48)
for side in (-1,1):
    mounted(box("Cardholder writing line",(side*1.72,6.568,13.76),(2.06,.018,.052),guide_red,.005),cardholder)
    mounted(box("Cardholder ruled wing",(side*1.72,6.64,13.72),(2.12,.12,.83),guide_plastic,.12),cardholder)
    mounted(box("Cardholder bracket foot",(side*2.25,6.31,13.05),(.32,.82,.55),steel,.08),cardholder)
    beam("Cardholder window jamb",(side*.67,6.64,13.52),(side*.53,6.70,14.38),.15,.12,alloy,cardholder)
    for mark in range(9):
        mounted(box("Writing line graduation",(side*(.90+.20*mark),6.568,13.76),
                    (.024,.018,.25 if mark%4==0 else .14),guide_red),cardholder)
mounted(box("Cardholder window crown",(0,6.70,14.39),(1.15,.12,.14),guide_plastic,.06),cardholder)
mounted(box("Cardholder bracket bridge",(0,6.57,13.18),(4.72,.16,.20),steel,.05),cardholder)

# IBM service manual PDF pp. 213–215. Dimensions and pivot travel are estimates.
def fixed_joint(name, xyz):
    obj=empty(name,xyz)
    origins[obj]=Vector(xyz)
    return obj

# IBM service manual PDF p.11 fig.1 and p.12 fig.5. The pulley centers,
# motor envelope and belt section are estimated for this chassis.
motor = fixed_joint("SerenaDriveMotor",(5,10.9,6.8))
mounted(shaft("Motor stator",(5,10.9,6.8),2.17,5.9,steel),motor)
for x in (1.98,8.02):
    mounted(shaft("Motor end bell",(x,10.9,6.8),2.03,.42,alloy),motor)
    mounted(box("Motor mounting foot",(x,10.9,4.68),(.64,4.5,.42),black),motor)
pulley=joint("SerenaMotorPulley",(9.32,10.9,6.8),motor)
mounted(shaft("Motor pulley",(9.32,10.9,6.8),1.08,.66,alloy),pulley)
mounted(shaft("Motor pulley setscrew",(9.69,11.60,6.8),.11,.10,black),pulley)
clutch_pulley=fixed_joint("SerenaClutchPulley",(9.32,3.5,7.8))
mounted(shaft("Cycle clutch pulley hub",(9.32,3.5,7.8),1.08,.69,steel),clutch_pulley)
mounted(shaft("Clutch pulley hub screw",(9.69,4.20,7.8),.11,.10,black),clutch_pulley)
# Continuous belt swept around the two equal pulleys in their common plane.
belt = fixed_joint("SerenaDriveBelt",(9.32,3.5,7.8))
belt_vertices=[]
belt_faces=[]
theta = atan2(-1,7.4)
for cy,cz,start in ((10.9,6.8,theta-pi/2),(3.5,7.8,theta+pi/2)):
    for n in range(25):
        a=start+pi*n/24
        for x,r in ((9.1,1.08),(9.54,1.08),(9.54,1.21),(9.1,1.21)):
            belt_vertices.append((x,cy+r*cos(a),cz+r*sin(a)))
for i in range(50):
    for j in range(4):
        k=(i+1)%50
        belt_faces.append((4*i+j,4*k+j,4*k+(j+1)%4,4*i+(j+1)%4))
mounted(mesh("Drive belt",belt_vertices,belt_faces,rubber),belt)

# Functional silhouettes from IBM service figures. Hidden mounting positions
# and articulation angles are comparative estimates, in centimeters.
pointer_red=mat("Carrier pointer red",(.64,.045,.025),.20)
mounted(mesh("Red carrier position pointer",
    [(-.13,-4.57,10.87),(.13,-4.57,10.87),(0,-4.57,10.49)],
    [(0,1,2)],pointer_red),carrier)
express=fixed_joint("SerenaExpressBellcrank",(15.9,2.35,6.80))
beam("Express keylever arm",(15.9,-6.85,7.26),(15.9,2.35,6.80),.24,.28,alloy,express)
beam("Express shoe arm",(15.9,2.35,6.80),(15.9,3.42,6.98),.24,.22,alloy,express)
mounted(box("Express clutch shoe",(15.9,3.42,6.98),(.46,.46,.19),ivory,.04),express)
tab_lever=joint("SerenaTabLever",(-2.80,-1.71,9.42))
beam("Carrier tab lever",(-2.80,-1.71,9.42),(-2.80,-2.70,8.63),.17,.25,steel,tab_lever)
lock=joint("SerenaLineLock",(0,-3.25,9.59))
beam("Margin latch finger",(0,-3.25,9.59),(0,-4.40,9.25),.21,.19,steel,lock)
bell=fixed_joint("SerenaBellHammer",(16.8,-3.12,8.72))
beam("Bell clapper wire",(16.8,-3.12,8.72),(16.8,-1.36,9.42),.10,.10,steel,bell)
mounted(shaft("Bell hammer head",(16.8,-1.36,9.42),.22,.31,alloy),bell)
shaft("Margin bell gong",(16.8,-.38,9.48),.92,.27,gold)

# IBM service manual PDF pp. 171–172. The right-side ratchet is keyed to
# the platen. Use the illustrated 54-tooth option as a reconstruction.
ratchet_profile=[]
for tooth in range(54):
    for phase,radius in ((0,1.51),(.78,1.70),(.93,1.70)):
        a=2*pi*(tooth+phase)/54
        ratchet_profile.append((8.7+radius*cos(a),13.75+radius*sin(a)))
ratchet = empty("SerenaIndexRatchet",(0,8.7,13.75))
attach(section("Index ratchet",20.42,20.78,ratchet_profile,steel,.008),ratchet)
pawl=fixed_joint("SerenaIndexPawl",(20.60,5.54,11.30))
mounted(section("Index pawl carrier",20.40,20.55,
    [(5.32,11.23),(5.55,11.02),(7.82,12.03),(7.72,12.42),(5.70,11.62)],alloy,.035),pawl)
mounted(section("Index pawl",20.52,20.72,
    [(6.95,11.83),(7.82,12.04),(8.28,12.23),(8.15,12.44),(7.91,12.28),(7.01,12.15)],steel,.018),pawl)
mounted(shaft("Pawl pivot pin",(20.59,5.54,11.30),.21,.58,steel),pawl)
beam("Index transfer lever",(20.60,5.54,11.30),(20.60,4.65,9.35),.24,.28,alloy,pawl)

keylever=fixed_joint("SerenaCorrectionInterposer",(13.3,-6.0,4.90))
beam("Correcting keylever",(13.3,-16.4,4.96),(13.3,-6.0,4.90),.22,.32,steel,keylever)
beam("Backspace keylever actuating lug",(13.3,-8.04,4.91),(12.96,-7.78,5.73),.18,.23,alloy,keylever)
mode=fixed_joint("SerenaCorrectionLatch",(14.2,1.65,8.05))
beam("Mode actuating bellcrank",(14.2,1.65,8.05),(14.2,1.95,9.31),.32,.25,steel,mode)
beam("Correcting torque bar link",(14.2,1.95,9.31),(14.2,.74,9.07),.14,.19,steel,mode)
beam("Correcting keylever link",(13.3,-6.0,4.90),(14.2,1.66,7.82),.15,.15,alloy,keylever)
mounted(shaft("Correcting torque bar",(0,1.65,8.05),.17,36.2,steel),mode)
mounted(box("Torque bar actuating flange",(0,1.62,8.28),(36.2,.14,.44),alloy,.04),mode)


# One representative M key train. IBM service manual PDF pp. 22–24, 49–56.
# Component profiles and station spacing are estimates. The two tape circuits
# use independent carrier returns so carriage movement cancels in each loop.
selector_metal = mat("Blued selector steel", (.17,.22,.26), .72)
tilt_metal = mat("Tilt selector tempered steel", (.23,.34,.38), .64)
rotate_metal = mat("Rotate selector bronze patina", (.37,.31,.21), .66)
tape_metal = mat("Polished selection tape", (.62,.65,.64), .83)
key_x = 2.64
lever = fixed_joint("SerenaSelectorKeylever",(key_x,-6.85,5.12))
beam("M keylever", (key_x,-14.23,5.40),(key_x,-6.85,5.12),.22,.31,selector_metal,lever)
beam("Keylever pawl", (key_x,-11.72,5.30),(key_x,-11.72,4.54),.20,.33,steel,lever)
mounted(shaft("Keylever pivot pin",(key_x,-6.85,5.12),.18,.56,steel),lever)
interposer = fixed_joint("SerenaSelectorInterposer",(key_x,-9.2,4.45))
beam("M interposer blade",(key_x,-12.15,4.47),(key_x,-4.15,4.47),.16,.40,steel,interposer)
channels = ("T1","T2","R2A","R1","R2","Neg5")
lug_order = (*channels[:3], "Common", *channels[3:])
for index, code in enumerate(lug_order):
    y = -10.82 + index*.88
    x = -5.65 + (len(channels) if code == "Common" else channels.index(code))*1.02
    # M operates T2 and negative five. Its blocking lugs suppress T1 and
    # all three positive rotate latches. The common lug occurs on every key.
    lug_depth = .62 if code == "Common" else .32
    lug = mounted(box("SerenaInterposerLug"+code,(key_x,y,4.08),(.18,lug_depth,.55),steel,.025),interposer)
    # The Blender inspection pose depicts M. Runtime shows the selected code.
    if code == "T2":
        lug.hide_render = True
        lug.hide_set(True)
    bail = fixed_joint("SerenaSelectorBail"+code,(0,y,3.88))
    mounted(shaft("Selector bail spindle "+code,(0,y,3.88),.115,24.2,selector_metal),bail)
    beam("Selector bail finger "+code,(key_x,y,3.88),(key_x,y+.22,4.12),.24,.20,steel,bail)
    beam("Selector crank "+code,(x,y,3.88),(x,y+.16,4.55),.20,.24,alloy,bail)
    if code == "Common":
        continue
    beam("Selector link "+code,(x,y+.16,4.55),(x,-3.04,5.90),.13,.17,steel,bail)
    latch = fixed_joint("SerenaLatch"+code,(x,-3.04,5.90))
    outline=[(-3.24,5.78),(-2.92,5.77),(-2.87,6.42),(-2.44,6.43),
             (-2.42,6.67),(-3.13,6.67)]
    latch_metal = tilt_metal if code.startswith("T") else rotate_metal
    mounted(section("Selector latch hook "+code,x-.11,x+.11,outline,latch_metal,.035),latch)
    mounted(shaft("Latch link pin "+code,(x,-3.03,5.92),.13,.34,steel),latch)
for name,x,width in (("Positive",-3.61,4.70),("Negative",-.55,.65)):
    bail=fixed_joint("Serena"+name+"Bail",(x,-2.50,6.73))
    mounted(box(name+" latch bail lip",(x,-2.50,6.73),(width,.27,.20),alloy,.03),bail)
for name,x,count in (("Tilt",-5.65,2),("Rotate",-3.61,3)):
    px=x+(.68 if count==2 else 1.02)
    lever=fixed_joint("Serena"+name+"Differential",(px,-2.98,6.94))
    balance = fixed_joint("SerenaTiltBalanceBeam",(x+.51,-2.98,6.89)) if name == "Tilt" else lever
    bank_metal = tilt_metal if name == "Tilt" else rotate_metal
    beam(name+" balance lever",(x,-2.98,6.89),(x+(count-1)*1.02,-2.98,6.89),.18,.24,bank_metal,balance)
    beam(name+" differential vertical link",(px,-2.98,6.89),(px,-2.87,8.45),.19,.22,steel,lever)
    beam(name+" differential bellcrank",(px,-2.87,8.45),(px,-1.65,8.92),.22,.29,selector_metal,lever)
    beam(name+" arm link",(px,-1.65,8.92),(-16,-.40 if name=="Tilt" else .35,9.26),.15,.19,steel,lever)
for name,y,z in (("Tilt",3.10,11.07),("Rotate",4.55,11.38)):
    radius=.51
    left=fixed_joint("Serena"+name+"Arm",(-16,y,z))
    right=fixed_joint("SerenaShiftArm" if name=="Rotate" else "SerenaFixedTiltPulley",(16,y,z))
    for side,arm in ((-1,left),(1,right)):
        x=side*16
        beam(name+" pulley arm",(x,-.40 if name=="Tilt" else .35,9.26),(x,y,z-.20),.28,.41,selector_metal,arm)
        for dz,r,h in ((-.15,.58,.09),(0,radius,.23),(.15,.58,.09),(.24,.15,.12)):
            mounted(shaft(name+" pulley",(x,y,z+dz),r,h,steel if dz else selector_metal,'Z'),arm)
    # Carrier is initially at x=-5. Carrier-parented points use local x.
    anchors=[((-1.4,y-radius,z),carrier),((-16,y-radius,z),left),
             ((-16,y+radius,z),left),((16,y+radius,z),right),
             ((16,y-radius,z),right),((2.70,y-radius,z),carrier)]
    for i,(pos,parent) in enumerate(anchors):
        joint(f"Serena{name}Tape{i}",pos,parent)
    for i,(a,b) in enumerate(((0,1),(2,3),(4,5))):
        x1=anchors[a][0][0] + (-5 if a==0 else 0)
        x2=anchors[b][0][0] + (-5 if b==5 else 0)
        span=box(f"Serena{name}Span{i}",((x1+x2)/2,anchors[a][0][1],z),(1,.055,.19),tape_metal,.008)
        span.scale.x=abs(x2-x1)
    mounted(box(name+" carrier tape clamp",(2.70,y-radius,z),(.38,.29,.36),selector_metal,.04),carrier)
    beam(name+" carrier tape connection",(-1.4,y-radius,z),(-.77,4.72,11.94),.095,.16,tape_metal,carrier)
mounted(box("Carrier casting",(0,3.35,10.05),(10.8,7.35,1.45),alloy,.47),carrier)
joint("SerenaContact",(0,6.84,13.56))
rocker = joint("SerenaRocker",(0,4.55,10.4))
mounted(shaft("Rocker trunnion",(0,4.55,10.4),.34,3.05,steel),rocker)
for sign in (-1,1):
    beam("Rocker fork arm",(sign*1.21,4.55,10.4),(sign*1.21,4.85,13.08),.24,.48,alloy,rocker)
mounted(shaft("Tilt bearing pin",(0,4.85,13.65),.19,2.95,steel),rocker)
tilt = joint("SerenaTilt",(0,4.85,13.65),rocker)
ring("Tilt ring lower race",(0,4.85,12.53),1.08,.115,steel,tilt)
for sign in (-1,1):
    beam("Tilt ring lug",(sign*1.02,4.85,12.53),(sign*1.31,4.85,13.65),.18,.26,steel,tilt)
rotate = joint("SerenaRotate",(0,4.85,13.65),tilt)
mounted(shaft("Element mount and spindle",(0,4.85,12.27),.57,1.24,steel,'Z'),rotate)
mounted(shaft("Rotate detent wheel",(0,4.85,12.02),.94,.19,alloy,'Z',22),rotate)
element = joint("SerenaTypeElement",(0,4.85,13.65),rotate)
bpy.ops.mesh.primitive_uv_sphere_add(segments=44,ring_count=24,location=(0,4.85,13.65))
ball=mounted(finish(bpy.context.object,"Prestige Elite type element",steel),element)
ball.scale=(1.41,1.41,1.41)
for poly in ball.data.polygons: poly.use_smooth=True
# Each row lies on a spherical latitude. Its design normal reaches the
# platen normal when the selector tilt and nine-degree strike are combined.
asset_dir = ROOT / "GodivaStudio/machines/serena"
addresses = json.loads((asset_dir/"selection.json").read_text(encoding="utf-8"))["keys"]
specimen = json.loads((asset_dir/"specimen.json").read_text(encoding="utf-8"))
inferred = specimen.get("inferred_glyphs", {})
glyph_tiles = {**inferred, **specimen["glyphs"]}
scan = bpy.data.images.load(str(asset_dir/"specimen.png"))
pixels = list(scan.pixels)
scan_width,scan_height = scan.size
glyph_by_face = {(face["tilt"],(face["rotate"]+shift*11)%22): face["glyph"]
                 for pair in addresses.values() for shift,face in enumerate(pair)}

def relief(glyph, normal, right, up):
    # Register contours at original print pitch. The positive X direction on
    # paper points left when looking back at the typeface from the platen.
    x0,y0,w,h = glyph_tiles[glyph]
    unit = 2.54 / specimen["specimen_pitch_cpi"] / w
    mask = {(x,y) for y in range(h) for x in range(w)
            if pixels[((scan_height-1-y0-y)*scan_width + x0+x)*4+3] >= .30}
    vertices,indices,faces = [],{},[]
    def vertex(x,y,level):
        key = x,y,level
        if key not in indices:
            indices[key] = len(vertices)
            vertices.append(right*((x-w/2)*unit)+up*((h/2-y)*unit)+normal*level)
        return indices[key]
    for x,y in sorted(mask):
        corners = ((x,y),(x+1,y),(x+1,y+1),(x,y+1))
        faces.append(tuple(vertex(a,b,.009) for a,b in corners))
        faces.append(tuple(vertex(a,b,0) for a,b in reversed(corners)))
        for j,(dx,dy) in enumerate(((0,-1),(1,0),(0,1),(-1,0))):
            if (x+dx,y+dy) in mask:
                continue
            a,b = corners[j],corners[(j+1)%4]
            faces.append((vertex(*a,0),vertex(*b,0),vertex(*b,.009),vertex(*a,.009)))
    obj=mesh(("Raised inferred " if glyph in inferred else "Raised specimen ")+glyph,vertices,faces,steel)
    obj.location=Vector((0,4.85,13.65))+normal*1.485
    mounted(obj,element)

row_angles = (9, -3, -15, -27)
for j,latitude in enumerate(row_angles):
    lat = radians(latitude)
    for i in range(22):
        az = 2*pi*i/22
        normal = Vector((sin(az)*cos(lat),cos(az)*cos(lat),sin(lat)))
        pos = Vector((0,4.85,13.65)) + normal*1.43
        right = Vector((cos(az),-sin(az),0))
        up = Vector((-sin(az)*sin(lat),-cos(az)*sin(lat),cos(lat)))
        face = box(f"SerenaFace_R{j}_C{i:02d}",pos,(.315,.29,.11),alloy,.025)
        face.rotation_euler = Matrix((right,-up,normal)).transposed().to_euler()
        glyph = glyph_by_face[j,i]
        relief(glyph,normal,right,up)
        mounted(face,element)
mounted(shaft("Element latch cap",(0,4.85,14.91),.91,.24,black,'Z'),element)
tab = mounted(box("Element release tab",(0,4.85,15.11),(1.22,1.16,.18),keys,.10),element)
for body,dy,size in (("12",.38,.20),("IBM",.12,.19),("PRESTIGE",-.12,.21),("ELITE 72",-.36,.21)):
    mounted(legend(body,(0,4.85+dy,15.207),size,ivory),tab)
for name,side,base,tip in [
    ("SerenaTiltDetent",-1,(-1.48,3.96,11.45),(-1.16,4.83,12.56)),
    ("SerenaRotateDetent",1,(1.46,3.98,11.31),(.84,4.79,12.02))]:
    pawl = joint(name,base,rocker)
    mounted(shaft(name+" pivot pin",base,.19,.49,steel),pawl)
    beam(name+" pawl",base,tip,.16,.24,steel,pawl)
for sign,label in ((-1,"Tilt"),(1,"Rotate")):
    pulley=(sign*3.43,3.69,11.19)
    mounted(shaft(label+" tape pulley",pulley,.46,.24,steel,'Z'),carrier)
    beam(label+" tape return",(sign*4.85,3.35,11.19),pulley,.08,.17,alloy,carrier)
    beam(label+" tape drive",pulley,(sign*.79,4.85,11.77),.07,.15,steel,carrier)
cassette = joint("SerenaRibbonCassette",(0,.74,11.55))
# Owner close-ups 1000187395�98 show a scalloped cartridge housing and
# dark wound film through arc-shaped openings, with the winding arbor exposed.
exec(compile(Path(__file__).with_name("film_cartridge.py").read_bytes(),
             "film_cartridge.py", "exec"), globals())
ribbon = joint("SerenaRibbonLift",(0,6.74,12.76))
correction = joint("SerenaCorrectionLift",(0,6.79,12.28))
joint("SerenaCorrectionCapture",(0,6.815,12.28),correction)

# IBM operating instructions, PDF pp. 18 and 20. The cartridge remains
# seated while both correcting spools lift vertically behind its back edge.
for name, lever_pivot, grip in (
        ("SerenaRibbonLoadLever", (3.42,.34,10.68), (4.92,-1.82,11.46)),
        ("SerenaTapeLoadLever", (4.93,2.14,11.04), (5.04,.18,11.96))):
    lever = joint(name,lever_pivot)
    mounted(shaft(name+" shoulder",lever_pivot,.24,.30,steel,'Z'),carrier)
    beam(name+" arm",lever_pivot,grip,.32,.18,alloy,lever)
    mounted(box(name+" grip",grip,(.44,.80,.33),keys,.09),lever)
mounted(box("Ribbon load stop",(2.30,-2.28,11.24),(.30,.36,.66),steel,.05),carrier)

# IBM service manual, PDF p. 217, Fig. 14. The right guide follows the
# tape load lever. Its lug also swings the separate spiked feed wheel away.
guide_pivot=(4.93,2.14,11.04)
guide_center=(3.48,5.78,12.04)
guide_release=joint("SerenaTapeGuideRelease",guide_pivot)
beam("Tape load guide link",guide_pivot,guide_center,.17,.14,steel,guide_release)
feed_pivot=(3.17,3.62,11.17)
wheel_center=(4.14,3.78,11.65)
feed_swing=joint("SerenaTapeFeedSwing",feed_pivot)
beam("Tape feed swing arm",feed_pivot,wheel_center,.22,.16,alloy,feed_swing)
mounted(shaft("Tape feed spiked wheel",wheel_center,.29,.37,steel,'Z'),feed_swing)
for tooth in range(12):
    angle=tooth*2*pi/12
    tip=(wheel_center[0]+.30*cos(angle),wheel_center[1]+.30*sin(angle),wheel_center[2])
    spike=box("Tape feed spike",tip,(.13,.052,.24),steel,.012)
    spike.rotation_euler.z=angle
    mounted(spike,feed_swing)

# Endpoints 2 and 3 travel with the vibrating guides. The right correcting
# roller and its anchor travel with the tape load guide link.
ribbon_route = [(-4.30,2.74,12.42),(-4.70,3.32,12.63),(-1.78,6.74,12.76),
                (1.78,6.74,12.76),(4.70,3.32,12.63),(4.30,2.74,12.42)]
tape_route = [(-4.87,5.03,11.72),(-3.48,5.96,12.10),(-1.975,6.79,12.28),
              (1.975,6.79,12.28),(3.48,5.96,12.10),(4.87,5.03,11.72)]
for prefix,route,lift in (("SerenaRibbonRoute",ribbon_route,ribbon),
                          ("SerenaCorrectionRoute",tape_route,correction)):
    for index,point in enumerate(route):
        parent = lift if index in (2,3) else carrier
        if lift == correction and index == 4:
            parent = guide_release
        joint(prefix+str(index),point,parent)
for side in (-1,1):
    mounted(shaft("Ribbon guidepost",(side*4.56,3.35,12.54),.13,.79,steel,'Z'),carrier)
    mounted(shaft("Tape threading roller" if side>0 else "Tape threading post",
                  (side*3.48,5.78,12.04),.16,.66,alloy,'Z'),guide_release if side>0 else carrier)
wire_base=(.70,6.54,11.78)
wire_tip=(.70,6.64,12.59)
separator=joint("SerenaTapeSeparator",wire_base)
beam("Tape separator wire",wire_base,wire_tip,.058,.058,steel,separator)
ribbon_span=joint("SerenaRibbonSpan",(0,6.74,12.76),ribbon)
tape_span=joint("SerenaTapeSpan",(0,6.79,12.28),correction)
for sign in (-1,1):
    spool=joint("SerenaCorrectionSupply" if sign<0 else "SerenaCorrectionTakeup",(sign*4.40,4.58,11.68))
    mounted(shaft("Correction tape spool",(sign*4.40,4.58,11.68),1.28,.50,ivory,'Z'),spool)
    mounted(shaft("Orange spool hub",(sign*4.40,4.58,12.06),.40,.70,orange,'Z'),spool)
    for angle in (0,2*pi/3,4*pi/3):
        spoke=box("Hub grip",(sign*4.40+.27*cos(angle),4.58+.27*sin(angle),12.43),(.28,.12,.07),orange,.025)
        spoke.rotation_euler.z=angle
        mounted(spoke,spool)
    beam("Ribbon guide finger",(sign*2.02,6.07,11.45),(sign*1.79,6.74,13.07),.13,.22,steel,ribbon)
    beam("Correction guide finger",(sign*2.33,6.02,11.23),(sign*1.99,6.79,12.48),.13,.16,alloy,correction)
mounted(box("Printing ribbon span",(0,6.74,12.76),(3.56,.045,.56),rubber,.01),ribbon_span)
mounted(box("Correction tape span",(0,6.79,12.28),(3.95,.035,.39),ivory,.008),tape_span)

for module in ("copy_control", "edge_guide", "impression_control", "cycle_clutch", "motor_drive", "carrier_return", "escapement", "cabinet_service", "rear_scales", "rear_badge", "key_legends", "case_finish"):
    source = Path(__file__).with_name(module + ".py")
    exec(compile(source.read_bytes(), str(source), "exec"), globals())

group("06 • Studio and inspection cameras")
studio=mat("Studio warm grey",(.43,.40,.36),0,.87)
box("Studio plinth",(0,0,-.25),(440,440,.49),studio,.07)
def aim(o,target):
    o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
def camera(name,pos,target,span):
    data=bpy.data.cameras.new(name)
    o=finish(bpy.data.objects.new(name,data),name)
    o.location=pos
    aim(o,target)
    data.type='ORTHO'
    data.ortho_scale=span
    data.clip_end=1000
    return o
closed=camera("Exterior • operator three-quarter",(32,-81,61),(0,-.3,8),67)
opened=camera("Open cover • operator inspection",(22,-79,66),(0,1.1,13.5),65)
for pos,energy,diameter in [((-36,-50,80),115000,52),((50,-12,48),70000,50),((0,53,62),100000,38)]:
    light=bpy.data.lights.new("Softbox",'AREA')
    light.energy=energy
    light.shape='DISK'
    light.size=diameter
    o=finish(bpy.data.objects.new("Softbox",light),"Softbox")
    o.location=pos
    aim(o,(0,0,6))
scene.world=bpy.data.worlds.new("Soft grey studio")
scene.world.use_nodes=True
scene.world.node_tree.nodes.get("Background").inputs[0].default_value=(.33,.33,.33,1)
scene.camera=closed
scene.render.engine='CYCLES'
scene.cycles.samples=12
scene.cycles.use_denoising=True
scene.render.resolution_x=1100
scene.render.resolution_y=790
scene.render.resolution_percentage=100
scene["spacing_selector_default_cpi"]=12
scene["case_dimensions_source"]="Approximate comparative Model 895 scale, owner photographs control shape."
scene.frame_end=40
for frame,angle in ((1,0),(40,-69)):
    pivot.rotation_euler.x=radians(angle)
    pivot.keyframe_insert(data_path="rotation_euler",frame=frame)
scene.timeline_markers.new("Cover closed",frame=1)
scene.timeline_markers.new("Cover open",frame=40)
scene.frame_set(1)
bpy.ops.object.select_all(action='DESELECT')
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_perspective='CAMERA'
        area.spaces.active.overlay.show_overlays=False
        area.spaces.active.shading.color_type='MATERIAL'
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"Serena - IBM Correcting Selectric II.blend"))
if "--preview" in sys.argv:
    for frame,cam,name in [(1,closed,"Exterior"),(40,opened,"Cover open")]:
        scene.frame_set(frame)
        scene.camera=cam
        scene.render.filepath=str(ROOT/f"Serena - {name}.png")
        bpy.ops.render.render(write_still=True)


if "--glb" in sys.argv:
    bpy.data.objects["SerenaInterposerLugT2"].hide_set(False)
    bpy.data.objects["SerenaInterposerLugT2"].hide_render = False
    scene.frame_set(1)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in list(scene.objects):
        if obj.users_collection[0].name.startswith("06"):
            continue
        if obj.type == 'FONT':
            bpy.context.view_layer.objects.active = obj
            obj.select_set(True)
            bpy.ops.object.convert(target='MESH')
            obj.select_set(False)
    for obj in scene.objects:
        obj.select_set(not obj.users_collection[0].name.startswith("06"))
    output = ROOT / "GodivaStudio/machines/serena/serena.glb"
    output.parent.mkdir(exist_ok=True, parents=True)
    bpy.ops.export_scene.gltf(filepath=str(output), use_selection=True,
        export_apply=True, export_animations=False, export_yup=True)
