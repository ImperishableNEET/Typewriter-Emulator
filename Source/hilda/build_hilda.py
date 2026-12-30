"""Build Hilda's editable Olympia SM9 and Godot model from the owner photo study.

Run Blender in background with --factory-startup --python-exit-code 1 --python this_file.
Dimensions are relative. The owner's exterior images establish proportions; linkage
pivots and the shift travel are working approximations. See References/Hilda/README.md.
"""
from pathlib import Path
import json
import math
import os
import tempfile

import bpy
from mathutils.geometry import delaunay_2d_cdt
import numpy as np
from mathutils import Matrix, Vector


ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "GodivaStudio/machines/hilda"
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 60
markings = json.loads(Path(__file__).with_name("hilda_markings.json").read_text(encoding="utf-8"))


def material(name, rgb, metal=0, rough=.4):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    for prop, value in (("Base Color", (*rgb, 1)), ("Metallic", metal), ("Roughness", rough)):
        p.inputs[prop].default_value = value
    return m


enamel = material("Olympia • warm ivory enamel", (.70,.64,.49), .16,.31)
base = material("Olympia • textured basalt chassis", (.17,.16,.14), .32,.54)
ivory = material("Olympia • cream keytop", (.82,.775,.638), .02,.32)
sage = material("Olympia • sea green controls", (.34,.49,.375), .05,.31)
steel = material("Olympia • bright steel", (.74,.74,.72), 1.0,.16)
barsteel = material("Olympia • typebar steel", (.38,.375,.34), .70,.32)
dark = material("Olympia • phosphated iron", (.053,.054,.051), .65,.39)
rubber = material("Olympia • platen rubber", (.032,.030,.028), .03,.74)
black = material("Olympia • black legends", (.013,.013,.012), .03,.44)
satin = material("Olympia • satin type segment", (.30,.27,.23), .70,.42)
red = material("Olympia • red silk", (.32,.022,.029), .0,.82)
ribbonblack = material("Olympia • black silk", (.028,.019,.025), .0,.82)
teal = material("Olympia • segment medallion", (.112,.18,.18), .24,.46)
blue = material("Olympia • selector blue", (.017,.044,.14))


def pivot(name, xyz=(0,0,0), parent=None):
    obj = bpy.data.objects.new(name, None)
    scene.collection.objects.link(obj)
    obj.empty_display_type = 'PLAIN_AXES'
    obj.empty_display_size = .06
    obj.location = xyz
    if parent:
        # All geometry below is authored at rest in machine coordinates.
        obj.parent = parent
        obj.location = Vector(xyz) - world_origin(parent)
    return obj


def world_origin(obj):
    return obj.location + world_origin(obj.parent) if obj.parent else obj.location.copy()


def mesh(name, verts, faces, mat, parent):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    obj.data.materials.append(mat)
    obj.parent = parent
    obj.location = -world_origin(parent)
    return obj


def soften(obj, amount, steps=3):
    if amount:
        m = obj.modifiers.new("Rolled edges", 'BEVEL')
        m.width, m.segments = amount, steps
        m = obj.modifiers.new("Face normals", 'WEIGHTED_NORMAL')
        m.keep_sharp = True
    return obj


def skin(name, rings, mat, parent, bevel=0):
    n = len(rings[0])
    faces = [tuple(range(n-1,-1,-1))]
    for k in range(len(rings)-1):
        for i in range(n):
            a, b = n*k+i, n*k+(i+1)%n
            faces.append((a,b,b+n,a+n))
    faces.append(tuple(range(n*(len(rings)-1),n*len(rings))))
    return soften(mesh(name,[v for ring in rings for v in ring],faces,mat,parent),bevel)


def box(name, loc, dims, mat, parent, bevel=.008):
    x,y,z = loc
    a,b,c = (v/2 for v in dims)
    return skin(name,[[(x+i*a,y+j*b,z+k*c) for i,j in ((-1,-1),(1,-1),(1,1),(-1,1))]
                      for k in (-1,1)],mat,parent,bevel)


def rod(name, a, b, r, mat, parent, n=12):
    a,b = Vector(a),Vector(b)
    ax = (b-a).normalized()
    v = ax.cross(Vector((0,0,1)) if abs(ax.z)<.9 else Vector((0,1,0))).normalized()
    w = ax.cross(v)
    rings = [[center + r*(v*math.cos(i*math.tau/n)+w*math.sin(i*math.tau/n))
              for i in range(n)] for center in (a,b)]
    ob=skin(name,rings,mat,parent)
    for p in ob.data.polygons[1:-1]:
        p.use_smooth=True
    return ob


def pin_wire(name,start,end,radius):
    # Unit-length geometry also gives the desktop solver an unambiguous local
    # axis. Blender's constraints keep the wire seated during manual posing.
    wire=rod(name,(0,0,0),(0,1,0),radius,steel,frame,8)
    follow=wire.constraints.new('COPY_LOCATION')
    follow.target=start
    stretch=wire.constraints.new('STRETCH_TO')
    stretch.target=end
    stretch.rest_length=1.
    stretch.volume='NO_VOLUME'
    return wire


def text(name, label, loc, size, mat, parent, tilt=0, font=None):
    curve=bpy.data.curves.new(name,'FONT')
    curve.body,curve.size,curve.align_x,curve.align_y=label,size,'CENTER','CENTER'
    curve.resolution_u=4
    if font:
        curve.font=font
    ob=bpy.data.objects.new(name,curve)
    scene.collection.objects.link(ob)
    data=bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(ob,do_unlink=True)
    ob=bpy.data.objects.new(name,data)
    scene.collection.objects.link(ob)
    ob.data.materials.append(mat)
    ob.parent=parent
    ob.location=Vector(loc)-world_origin(parent)
    ob.rotation_euler.x=tilt
    return ob


def cast_script(name,loops,mat,parent):
    """Raise a rounded polished crest over a closed casting with a flat mounting face."""
    width,height=.564,.585
    rings=[np.asarray(loop)*np.array((width,height))/1000 for loop in loops]
    contours=np.concatenate(rings)
    left,bottom=contours.min(axis=0)
    right,top=contours.max(axis=0)

    def inside(points):
        x,y=points.T
        filled=np.zeros(len(points),dtype=bool)
        for ring in rings:
            for a,b in zip(ring,np.roll(ring,-1,axis=0)):
                if abs(a[1]-b[1])>1e-12:
                    across=a[0]+(y-a[1])*(b[0]-a[0])/(b[1]-a[1])
                    filled^=((a[1]>y)!=(b[1]>y)) & (x<across)
        return filled

    # Closely spaced interior samples let highlights wrap smoothly around each
    # stroke. Constrained edges preserve all counters and the separate i dot.
    gx,gy=np.meshgrid(np.arange(left,right,.0025),np.arange(bottom,top,.0025))
    lattice=np.column_stack((gx.ravel(),gy.ravel()))
    points=np.concatenate((contours,lattice[inside(lattice)]))
    edges=[]
    start=0
    for ring in rings:
        edges.extend((start+i,start+(i+1)%len(ring)) for i in range(len(ring)))
        start+=len(ring)
    result=delaunay_2d_cdt([Vector(p) for p in points],edges,[],0,1e-8)
    plan=np.array(result[0])
    tris=np.array(result[2])
    caps=tris[inside(plan[tris].mean(axis=1))].tolist()
    distance=np.full(len(plan),float("inf"))
    for ring in rings:
        for a,b in zip(ring,np.roll(ring,-1,axis=0)):
            line=b-a
            t=np.clip(((plan-a)*line).sum(axis=1)/max(line@line,1e-15),0,1)
            delta=plan-(a+t[:,None]*line)
            distance=np.minimum(distance,(delta*delta).sum(axis=1))
    radius=.007
    fraction=np.clip(np.sqrt(distance)/radius,0,1)
    height=.0023+.0063*np.sqrt(1-(1-fraction)**2)
    amount=len(plan)
    verts=[(x,y,z) for (x,y),z in zip(plan,height)]+[(x,y,-.0005) for x,y in plan]
    boundary=set()
    for face in caps:
        for a,b in zip(face,face[1:]+face[:1]):
            if (b,a) in boundary:
                boundary.remove((b,a))
            else:
                boundary.add((a,b))
    faces=caps+[tuple(i+amount for i in reversed(face)) for face in caps]
    faces.extend((b,a,a+amount,b+amount) for a,b in sorted(boundary))
    obj=mesh(name,verts,faces,mat,parent)
    for face in list(obj.data.polygons)[:len(caps)]:
        face.use_smooth=True
    return obj


frame=pivot("HildaFrame")
cover=pivot("HildaRibbonCover",parent=frame)
car=pivot("HildaCarriage",parent=frame)
basket=pivot("HildaShiftBasket",parent=frame)

# Owner photos 01, 02 and 12: a thin shell lip follows the deeper rising base.
for side in (-1,1):
    name="Left" if side<0 else "Right"
    profile=[(-1.58,.14),(-1.58,.25),(-.9,.38),(-.30,.54),
             (.70,.68),(1.08,.58),(1.43,.69),(1.47,.53),(1.32,.13)]
    rings=[[(x,y,z) for y,z in reversed(profile)] for x in sorted((side*1.51,side*1.66))]
    skin(name+" lower casting",rings,base,frame,.033)
    for y in (-1.13,1.10):
        rod(name+" rubber foot",(side*1.34,y,.045),(side*1.34,y,.15),.12,rubber,frame,20)
box("Lower keyboard well",(0,-.58,.18),(3.12,1.99,.09),dark,frame,.045)
def rear_profile(name,points,y,depth,mat,parent,edge=.008):
    # Counterclockwise at the back; outward face normal points toward +Y.
    return skin(name,[[(x,k,z) for x,z in points] for k in (y-depth,y)],mat,parent,edge)


def cut(opening,cutter):
    boolean=opening.modifiers.new("Through opening",'BOOLEAN')
    boolean.operation='DIFFERENCE'
    boolean.object=cutter
    bpy.context.view_layer.objects.active=opening
    bpy.ops.object.modifier_apply(modifier=boolean.name)
    bpy.data.objects.remove(cutter,do_unlink=True)


# The straight-on rear photograph establishes the two removable end pieces,
# rectangular lower openings, notched paper table and screw arrangement.
rear=rear_profile("Removable central rear casting",
                  [(-1.285,.114),(-1.46,.749),(1.46,.749),(1.285,.114)],
                  1.445,.16,base,frame,.022)
for s in (-1,1):
    points=[(s*1.475,.749),(s*1.65,.73),(s*1.49,.113),(s*1.303,.113)]
    rear_profile("Rear casting side seam",points if s==1 else points[::-1],1.443,.16,base,frame,.018)
    cut(rear,box("recess cutter",(s*1.085,1.40,.179),(.145,.27,.054),black,frame,0))
    box("Inner darkness of rear opening",(s*1.085,1.30,.179),(.164,.016,.072),rubber,frame,.003)
plate_stock=material("Olympia • satin identification plate",(.53,.51,.46),.54,.45)
plate_ink=material("Olympia • identification plate ink",(.017,.014,.012),0,.58)
box("Rebated maker plate surround",(0,1.446,.446),(.879,.011,.157),base,frame,.015)
box("Metal identification plate",(0,1.453,.446),(.854,.010,.133),plate_stock,frame,.004)


plate_font=None
for candidate in ("C:/Windows/Fonts/arialbd.ttf","/Library/Fonts/Arial Bold.ttf",
                  "/usr/share/fonts/truetype/liberation2/LiberationSans-Bold.ttf",
                  "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"):
    if Path(candidate).is_file():
        plate_font=bpy.data.fonts.load(candidate,check_existing=True)
        break

def rear_text(name,label,x,y,z,size,mat,parent):
    o=text(name,label,(x,y,z),size,mat,parent,math.pi/2,font=plate_font)
    o.rotation_euler.z=math.pi
    return o


# Owner 011702. The two headings differ in size, and the distributor line is italic.
def plate_line(name,label,x,z,width,height,italic=False):
    obj=rear_text(name,label,x,1.459,z,1,plate_ink,frame)
    verts=obj.data.vertices
    if italic:
        for vert in verts:
            vert.co.x+=vert.co.y*.18
    left,right=min(v.co.x for v in verts),max(v.co.x for v in verts)
    low,high=min(v.co.y for v in verts),max(v.co.y for v in verts)
    for vert in verts:
        vert.co.x=(vert.co.x-(left+right)/2)*width/(right-left)
        vert.co.y=(vert.co.y-(low+high)/2)*height/(high-low)

for label,x,z,w,h,italic in (
    ("OLYMPIA WERKE AG.",.211,.480,.325,.024,False),
    ("WILHELMSHAVEN",.211,.447,.267,.023,False),
    ("Made in Western Germany",.211,.414,.319,.019,False),
    ("Inter-Continental Trading Corporation",-.213,.480,.401,.020,True),
    ("90 West Street",-.209,.448,.174,.018,False),
    ("NEW YORK 6, N. Y.",-.209,.414,.276,.023,False)):
    plate_line("Maker plate "+label,label,x,z,w,h,italic)
box("Maker plate dividing rule",(0,1.459,.448),(.002,.001,.057),plate_ink,frame,0)
for x in (-.40,.40):
    rod("Plate rivet collar",(x,1.458,.446),(x,1.461,.446),.014,barsteel,frame,24)
    rings=[[(x+radius*math.cos(k*math.tau/24),depth,.446+radius*math.sin(k*math.tau/24))
            for k in reversed(range(24))] for radius,depth in ((.012,1.460),(.011,1.464),(.007,1.468),(.003,1.469))]
    head=skin("Plate rivet",rings,plate_stock,frame)
    for face in head.data.polygons[1:-1]:
        face.use_smooth=True
outline_mat=material("Worn foil lettering",(.36,.345,.29),.17,.56)
for z in (.203,.251):
    box("Trademark outline",(-.575,1.448,z),(.672,.002,.003),outline_mat,frame,.001)
for x in (-.911,-.239):
    box("Trademark outline",(x,1.448,.227),(.003,.003,.047),outline_mat,frame,.001)
trade=rear_text("US trademark",'"OLYMPIA" REG. U.S. PAT. OFF.',-.575,1.450,.226,1,outline_mat,frame)
vs=trade.data.vertices
left,right=min(v.co.x for v in vs),max(v.co.x for v in vs)
low,high=min(v.co.y for v in vs),max(v.co.y for v in vs)
for v in vs:
    v.co.x=(v.co.x-(left+right)/2)*.623/(right-left)
    v.co.y=(v.co.y-(low+high)/2)*.027/(high-low)
paper_back=rear_profile("Notched ivory carriage rear",[
    (-1.48,.808),(-1.48,1.222),(-.087,1.222),(-.087,1.158),
    (1.48,1.158),(1.48,.808)],1.419,.09,enamel,car,.009)
box("Inside of support recess",(.70,1.355,1.179),(1.55,.034,.061),dark,car,.008)
for s in (-1,1):
    xx=s*1.42
    cut(paper_back,rod("Drill",(xx,1.30,.933),(xx,1.48,.933),.035,dark,car,28))
    box("Backing behind bore",(xx,1.306,.933),(.10,.01,.10),dark,car)
    box("Polished carriage end cap",(s*1.545,1.366,1.014),(.145,.116,.417),steel,car,.022)
    for x,z in ((s*.117,1.019),(s*1.548,.938)):
        rod("Carriage slotted fastener",(x,1.410,z),(x,1.434,z),.035,barsteel,car,24)
        slot=box("Screwdriver slot",(x,1.435,z),(.047,.003,.007),dark,car,0)
        for vert in slot.data.vertices:
            dx,dz=vert.co.x-x,vert.co.z-z
            angle=1.54 if s<0 else .48
            vert.co.x=x+dx*math.cos(angle)-dz*math.sin(angle)
            vert.co.z=z+dx*math.sin(angle)+dz*math.cos(angle)
# Owner photo 20261126_004939: two telescoping bright metal sections.
# The outer channel returns around the edges of the narrower graduated slide.
mount_y, mount_z = 1.382, 1.22
rod("Paper rest hinge barrel",(0,mount_y-.034,mount_z),(0,mount_y+.032,mount_z),.046,barsteel,car,32)
support=pivot("HildaPaperSupport",(0,mount_y,mount_z),car)
slide=pivot("HildaPaperSupportSlide",(0,mount_y,mount_z+1.16),support)

def rest_channel(name,width,depth,length,start,parent):
    half=width/2
    wall=.004
    lip=.012
    profile=[(-half,depth),(-half,0),(-half+lip,0),(-half+lip,wall),
             (-half+wall,wall),(-half+wall,depth-wall),(half-wall,depth-wall),
             (half-wall,wall),(half-lip,wall),(half-lip,0),(half,0),(half,depth)]
    rings=[[(x,mount_y+y,mount_z+z) for x,y in profile] for z in [start,start+length]]
    return skin(name,rings,steel,parent,.0015)

rest_channel("Paper rest rolled outer channel",.154,.035,1.28,0,support)
rest_channel("Paper rest graduated slide",.129,.020,1.27,1.20,slide)
box("Paper rest retaining collar",(0,mount_y+.013,mount_z+1.257),(.159,.044,.030),steel,support,.004)
box("Paper rest scale enamel",(0,mount_y+.009,mount_z+1.864),(.080,.008,1.164),ivory,slide,.003)
box("Paper rest folded tip",(0,mount_y+.009,mount_z+2.459),(.108,.026,.022),steel,slide,.003)
for i in range(1,21):
    z=mount_z+2.412-(i-1)*.058
    if i in (1,5,10,15,20):
        text("Paper rest numeral "+str(i),str(i),(0,mount_y+.004,z),.029,black,slide,math.pi/2)
        for side in (-1,1):
            box("Paper rest numbered tick",(side*.031,mount_y+.004,z),(.013,.002,.0035),black,slide,0)
    else:
        box("Paper rest line graduation",(0,mount_y+.004,z),(.037,.002,.0035),black,slide,0)
box("Front fascia",(0,-1.525,.225),(3.28,.12,.13),base,frame,.040)
# A single folded cover. Sections wrap from the keyboard and typebasket openings
# over the radiused outside shoulders to the seam with the basalt casting.
# The front and rear corners also turn in plan. Photo 03 distinguishes the
# long concave keyboard slope from the short convex roll into the flat deck.
stations=[
    # y, crown z, half-width, inner edge x, bridge across the centre
    (-1.581,.277,1.585,1.41,True),(-1.577,.298,1.607,1.41,True),
    (-1.564,.313,1.627,1.41,True),(-1.542,.324,1.643,1.41,True),
    (-1.515,.334,1.652,1.41,True),(-1.467,.350,1.655,1.41,True),
    (-1.459,.352,1.655,1.444,False),(-1.443,.358,1.655,1.467,False),
    (-1.421,.366,1.655,1.480,False),(-1.39,.376,1.655,1.484,False),
    (-1.15,.462,1.655,1.484,False),(-.94,.541,1.655,1.484,False),
    (-.77,.611,1.655,1.484,False),(-.63,.683,1.655,1.484,False),
    (-.52,.752,1.655,1.484,False),(-.465,.815,1.655,1.484,False),
    (-.431,.870,1.655,1.476,False),(-.408,.906,1.655,1.452,True),
    (-.385,.940,1.655,1.452,True),(-.359,.979,1.655,1.452,True),
    (-.332,1.019,1.655,1.452,True),(-.312,1.048,1.655,1.452,True),
    (-.296,1.065,1.655,1.452,True),(-.277,1.073,1.655,1.452,True),
    (-.238,1.077,1.655,1.45,True),(-.143,1.081,1.655,.869,True),
    (-.139,1.081,1.655,.895,False),(-.127,1.082,1.655,.913,False),
    (-.107,1.083,1.655,.921,False),(-.083,1.084,1.655,.914,False),
    (.62,1.106,1.655,.405,False),(.663,1.107,1.655,.390,False),
    (.695,1.108,1.650,.390,False),(.724,1.106,1.637,.396,False),
    (.742,1.097,1.612,.411,False),(.751,1.077,1.583,.428,False)]
vertices,faces,lookup=[],[],{}
def vertex(x,y,z):
    point=(x,y,z)
    if point not in lookup:
        lookup[point]=len(vertices)
        vertices.append(point)
    return lookup[point]
def seam(y):
    for a,b in zip(seam_points,seam_points[1:]):
        if y<=b[0]:
            return a[1]+(b[1]-a[1])*(y-a[0])/(b[0]-a[0])
    return seam_points[-1][1]
seam_points=[(-1.59,.255),(-.9,.386),(-.30,.546),(.70,.686),(.76,.689)]
sections=[]
previous={}
for row,(y,top,width,opening,bridge) in enumerate(stations):
    current={}
    bottom=seam(y)
    rz=min(.061,(top-bottom)*.62)
    for side in (-1,1):
        shoulder=width-.084
        section=[(opening,top),(shoulder,top)]
        for step in range(1,9):
            angle=math.pi*.5*step/8
            section.append((shoulder+.072*math.sin(angle),top-rz*(1-math.cos(angle))))
        section.append((width,bottom))
        strip=[vertex(side*x,y,z) for x,z in section]
        current[side]=strip
        if row:
            prior=previous[side]
            for i in range(len(strip)-1):
                q=(prior[i],prior[i+1],strip[i+1],strip[i])
                faces.append(q if side==1 else q[::-1])
    if row and stations[row-1][4]:
        faces.append((previous[-1][0],previous[1][0],current[1][0],current[-1][0]))
    previous=current
    sections.append(current)
# Close each end across the formed shoulder as well as the flat sill.
first,last=sections[0],sections[-1]
faces.append(tuple(first[1][::-1]+first[-1]))
for side in (-1,1):
    cap=last[side]
    x,y,z=vertices[cap[0]]
    lower=vertex(x,y,z-.032)
    corner=vertex(side*(stations[-1][2]-.043),y,z-.032)
    face=tuple(cap+[corner,lower])
    faces.append(face if side==1 else face[::-1])
# Form the return along the entire keyboard opening. On the badge rail the
# enamel rolls toward the keys, then tucks back beneath the folded front.
# Carry that same roll around each rounded corner and down the inner cheeks.
rim = ([sections[i][-1][0] for i in range(6,18)] +
       [sections[i][1][0] for i in range(17,5,-1)])
for depth, tuck in ((.004,-.004),(.010,-.0045),(.017,-.003),(.056,.012)):
    inner=[]
    for sign, rows in ((-1,range(6,18)),(1,range(17,5,-1))):
        for i in rows:
            x,y,z=vertices[sections[i][sign][0]]
            # Outward plan normals of the opening at the rear fillets.
            angle={15:.08,16:.38,17:1.10}.get(i,0)
            inner.append(vertex(x+sign*tuck*math.cos(angle),
                                y+tuck*math.sin(angle),z-depth))
    for j in range(len(rim)):
        k=(j+1)%len(rim)
        faces.append((rim[k],rim[j],inner[j],inner[k]))
    rim=inner
badge_slope=.67
def badge_face_y(z):
    return -.408+(z-.906)*badge_slope

shell=mesh("One-piece rolled ivory cover",vertices,faces,enamel,cover)
for face in shell.data.polygons:
    face.use_smooth=True
gauge=shell.modifiers.new("Formed sheet thickness","SOLIDIFY")
gauge.thickness=.012
gauge.offset=-1
soften(shell,.004,3)
script_path=Path("C:/Windows/Fonts/BRUSHSCI.TTF")
script=bpy.data.fonts.load(str(script_path)) if script_path.exists() else None
# Standalone chrome casting. The crossed O, l loop, y/p descenders, i dot
# and upward terminal follow the owner's raised-cover close-up 004837.
chrome=material("Olympia • polished script casting",(.72,.73,.70),.72,.22)
badge=cast_script("Raised Olympia script",markings["ornament"],chrome,cover)
badge_tilt=math.atan2(1,badge_slope)
badge_z=.977
face=Vector((0,badge_face_y(badge_z),badge_z))
badge.location=face
badge.rotation_euler.x=badge_tilt

# Owner photo 09 shows an exclamation mark above the three-quarters fraction.
rows=[
    [("+","="),('"',"2"),("#","3"),("$","4"),("%","5"),("_","6"),("&","7"),
     ("'","8"),("(","9"),(")","0"),("*","-"),("!","¾"),("TAB",)],
    [("M R",)]+[(v,) for v in "QWERTYUIOP"]+[("¼","½"),("→",)],
    [("",)]+[(v,) for v in "ASDFGHJKL"]+[(":",";"),("@","¢")],
    [("",)]+[(v,) for v in "ZXCVBNM"]+[(",",","),(".","."),("?","/"),("",)]]

def crown(u,v):
    # Shallow transverse fingertip dish and a gentle rise towards the rear lip.
    return .113+.008*u*u+.0015*v*v+.008*v


def moulded_key(name,x,y,z,width,depth,mat,parent):
    rim=[]
    for i in range(48):
        a=i*math.tau/48
        cs,sn=math.cos(a),math.sin(a)
        rim.append((math.copysign(abs(cs)**.55,cs),math.copysign(abs(sn)**.55,sn)))
    rings=[]
    # The skirt narrows at its foot. The rolled front edge blends into the dished face.
    for wide,deep,high,tilt in ((.82,.83,0,.004),(.88,.89,.010,.005),
                                (.985,.980,.083,.008),(1,1,.101,.008),(.982,.986,.108,.008)):
        rings.append([(x+u*width*.5*wide,y+v*depth*.5*deep,z+high+v*tilt)
                      for u,v in rim])
    for scale in (1,.90,.73,.54,.35,.17,.035):
        rings.append([(x+u*width*.47*scale,y+v*depth*.47*scale,z+crown(u*scale,v*scale))
                      for u,v in rim])
    cap=skin(name,rings,mat,parent)
    for face in cap.data.polygons[1:]:
        face.use_smooth=True
    return cap


KEY_TILE = 192
KEY_GRID = 8
KEY_ATLAS_SIZE = KEY_TILE * KEY_GRID
key_face_image = bpy.data.images.new("Hilda photographed key legends", KEY_ATLAS_SIZE, KEY_ATLAS_SIZE, alpha=False)
printed_ivory = ivory.copy()
printed_ivory.name = "Olympia • printed cream keytops"
key_nodes = printed_ivory.node_tree.nodes
key_texture = key_nodes.new("ShaderNodeTexImage")
key_texture.image = key_face_image
key_texture.extension = 'EXTEND'
key_nodes.active = key_texture
printed_ivory.node_tree.links.new(key_texture.outputs["Color"], key_nodes.get("Principled BSDF").inputs["Base Color"])
key_tiles = []


def print_key_face(cap, contours, x, y, width, depth, crown_floor):
    """Map the photographed markings onto the actual molded surface."""
    tile = len(key_tiles)
    key_tiles.append(contours)
    cap.data.materials[0] = printed_ivory
    uv = cap.data.uv_layers.new(name="Key face")
    col, row = tile % KEY_GRID, tile // KEY_GRID
    blank = ((col + .04) / KEY_GRID, (row + .04) / KEY_GRID)
    for face in cap.data.polygons:
        if min(cap.data.vertices[i].co.z for i in face.vertices) < crown_floor:
            for loop_index in face.loop_indices:
                uv.data[loop_index].uv = blank
            continue
        for loop_index in face.loop_indices:
            vertex = cap.data.vertices[cap.data.loops[loop_index].vertex_index].co
            uv.data[loop_index].uv = ((col + .5 + (vertex.x - x) / width) / KEY_GRID,
                                     (row + .5 + (vertex.y - y) / depth) / KEY_GRID)


def bake_key_faces():
    def srgb(rgb):
        linear = np.asarray(rgb)
        return np.where(linear <= .0031308, linear * 12.92, 1.055 * linear**(1/2.4) - .055)

    stock = srgb(ivory.diffuse_color[:3])
    ink = srgb(black.diffuse_color[:3])
    pixels = np.ones((KEY_ATLAS_SIZE, KEY_ATLAS_SIZE, 4), dtype=np.float32)
    pixels[:, :, :3] = stock
    samples = KEY_TILE * 2
    positions = ((np.arange(samples) + .5) / samples - .5) * 1000 / .94
    for tile, contours in enumerate(key_tiles):
        filled = np.zeros((samples, samples), dtype=bool)
        for contour in contours:
            for (ax, ay), (bx, by) in zip(contour, contour[1:] + contour[:1]):
                if ay == by:
                    continue
                crosses = np.flatnonzero((positions >= min(ay, by)) & (positions < max(ay, by)))
                edge = ax + (positions[crosses] - ay) * (bx - ax) / (by - ay)
                filled[crosses] ^= positions[None, :] < edge[:, None]
        coverage = filled.reshape(KEY_TILE, 2, KEY_TILE, 2).mean(axis=(1, 3))[:, :, None]
        x, y = tile % KEY_GRID * KEY_TILE, tile // KEY_GRID * KEY_TILE
        pixels[y:y + KEY_TILE, x:x + KEY_TILE, :3] = stock + (ink - stock) * coverage
    key_face_image.pixels.foreach_set(pixels.ravel())
    key_face_image.update()
    key_face_image.pack()


shift_pivots={}
printing_keys=[]
part_names=json.loads((APP/"part_names.json").read_text(encoding="utf-8"))
for row,legends in enumerate(rows):
    pitch=.220
    for i,labels in enumerate(legends):
        pivot_x=(i-(len(legends)-1)/2)*pitch
        # Owner 004924 gives the row stagger in units of one letter-key pitch.
        x=(i-(len(legends)-1)/2+(.44,0,-.25,.25)[row])*.211
        y=-.493-.229*row
        z=.662-.080*row
        w=.183
        depth=.202
        if (row,i)==(0,12):
            y+=.028
            z+=.040
        elif (row,i)==(2,0):
            x+=.055
            y-=.021
            w=.138
            depth=.166
        p=frame
        capname=f"Key {row+1}-{i+1:02d}"
        is_shift=row==3 and i in (0,len(legends)-1)
        if is_shift:
            side=-1 if i==0 else 1
            x+=.043*side
            pivot_x+=.043*side
            w=.256
            p=pivot("HildaLeftShift" if side<0 else "HildaRightShift",(pivot_x,.10,.36),frame)
            shift_pivots[side]=p
        elif (row,i) in ((1,0),(2,0)):
            p=pivot("HildaMarginRelease" if row==1 else "HildaShiftLock",(pivot_x,.10,.36),frame)
        elif len(labels)==2 or (len(labels[0])==1 and labels[0].isalpha()):
            lower,upper=(labels[-1],labels[0]) if len(labels)==2 else (labels[0].lower(),labels[0])
            ident=part_names[lower] if len(labels)==2 else upper
            p=pivot(f"Hilda{ident}Key",(pivot_x,.10,.36),frame)
            capname=f"Hilda{ident}Keycap"
            printing_keys.append((pivot_x,row,ident,lower,upper,p))
        cap = moulded_key(capname,x,y,z,w,depth,sage if is_shift else ivory,p)
        rod(capname+" stem",(x,y,z+.013),(x,y+.035,z-.105),.016,steel,p,8)
        rod(capname+" lever",(x,y+.035,z-.105),(pivot_x,.10,.36),.011,barsteel,p,8)
        if capname.startswith("Hilda"):
            pickup=Vector((pivot_x,.10,.36)).lerp(Vector((x,y+.035,z-.105)),.46)
            pivot("Hilda"+ident+"KeyPin",pickup,p)
        if labels[0]:
            print_key_face(cap, markings["key_faces"][labels[-1]], x, y, w, depth, z + .100)
for x,w,s in ((-.930,.216,"clear"),(0,1.634,""),(.930,.216,"set")):
    cap = box("Spacebar" if not s else "Tab "+s,(x,-1.37,.354),(w,.201,.125),ivory,frame,.024)
    if s:
        print_key_face(cap, markings["key_faces"][s], x, -1.361, w, .201, .413)
bake_key_faces()
for i,m in enumerate((blue,ivory,red)):
    marker=box("Ribbon selector index "+str(i),(1.569,-.96-i*.075,.539-i*.028),(.041,.032,.012),m,cover,.004)
    for v in marker.data.vertices:
        v.co.z+=(v.co.y-(-.96-i*.075))*.37

# The photographs establish the radiating bar bank. Slot assignment within it
# is inferred from the lateral key positions and keeps H in the central slot.
def fan_sector(name,rad1,rad2,z,thick,mat):
    n=48
    angles=[-1.09+2.18*i/n for i in range(n+1)]
    def arc(radius,angles):
        return [(radius*math.sin(a),1.018-radius*math.cos(a)) for a in angles]
    xy=arc(rad2,angles)+arc(rad1,reversed(angles))
    return skin(name,[[(x,y,k) for x,y in xy] for k in (z,z+thick)],mat,basket,.009)
fan_sector("Cast smile-shaped typebar rest",1.28,1.335,.692,.045,barsteel)
fan_sector("Segment comb",.48,.698,.72,.041,satin)
fan_sector("De Luxe segment face",.015,.456,.757,.047,teal)
text("De Luxe script","De Luxe",(0,.730,.805),.124,ivory,basket,0,script)
printing_keys.sort(key=lambda entry:(entry[0],entry[1]))
h_slot=next(i for i,entry in enumerate(printing_keys) if entry[2]=="H")
contact_angle=2.54
print_face=Vector((0,.91,1.12))
shaft_height=.72
arm_length=(print_face.z-shaft_height)/math.sin(contact_angle)
shaft_radius=-arm_length*math.cos(contact_angle)
bar_axes=[]
links={}
for i,(key_x,key_row,ident,lower,upper,key_parent) in enumerate(printing_keys):
    span=h_slot if i<h_slot else len(printing_keys)-1-h_slot
    a=(i-h_slot)/span*1.055
    radial=Vector((math.sin(a),-math.cos(a),0))
    tangent=Vector((math.cos(a),math.sin(a),0))
    root=Vector((0,print_face.y,shaft_height))+shaft_radius*radial
    tip=root+arm_length*radial
    p=pivot(f"Hilda{ident}Bar",root,basket)
    bar_axes.append((p,a))
    tag=f"{ident} hammer"
    edge=(.009*math.cos(a),.009*math.sin(a))
    skin(tag+" blade",[[(v[0]+s*edge[0],v[1]+s*edge[1],v[2]+h) for v,s in
                        ((root,-1),(tip,-1),(tip,1),(root,1))] for h in (-.016,.016)],barsteel,p,.004)
    # Every dual-face slug must be square to the platen at impact, including
    # those attached to strongly angled outer bars. Construct at contact,
    # then inverse-rotate the complete head into its soldered resting pose.
    undo_contact=Matrix.Translation(root) @ Matrix.Rotation(contact_angle,4,tangent) @ Matrix.Translation(-root)
    slug=box(f"Hilda{ident}Slug",
             print_face+Vector((0,-.019,.013)),(.042,.037,.058),steel,p,.003)
    for vertex in slug.data.vertices:
        vertex.co=undo_contact @ vertex.co
    for face,offset in [(lower,0),(upper,.026)]:
        mark=text(f"{ident} typeface {offset:.3f}",face,print_face+Vector((0,.0004,offset)),.027,dark,p,math.pi/2)
        mark.matrix_basis=Matrix.Translation(-world_origin(p)) @ undo_contact @ Matrix.Translation(world_origin(p)) @ mark.matrix_basis
    wire_x=(i-h_slot)*.058
    link=pivot(f"Hilda{ident}Link",(wire_x,-.09,.32),frame)
    links[i]=link
    output_pin=pivot(f"Hilda{ident}OutputPin",(wire_x,-.205,.58),link)
    tail_pin=pivot(f"Hilda{ident}TailPin",root-radial*.035+Vector((0,0,-.010)),p)
    # Choose each stepped rocker's input radius so its two rigid draw wires
    # close at slug contact with the key lever depressed by 0.08 radians.
    # Tail position and lever proportions are reconstructed, not measured.
    rocker=world_origin(link)
    heel=world_origin(tail_pin)
    heel_full=root+Matrix.Rotation(-contact_angle,3,tangent) @ (heel-root)
    output_arm=world_origin(output_pin)-rocker
    wire_length=(world_origin(output_pin)-heel).length
    lo,hi=0.,.8
    for _ in range(30):
        angle=(lo+hi)*.5
        output_full=rocker+Matrix.Rotation(angle,3,'X') @ output_arm
        if (output_full-heel_full).length < wire_length:
            lo=angle
        else:
            hi=angle
    key_pin=world_origin(bpy.data.objects[f"Hilda{ident}KeyPin"])
    key_center=world_origin(key_parent)
    key_full=key_center+Matrix.Rotation(.08,3,'X') @ (key_pin-key_center)
    input_arm=Vector((0,-.14,-.076))
    arm_full=Matrix.Rotation((lo+hi)*.5,3,'X') @ input_arm
    rest_delta=rocker-key_pin
    full_delta=rocker-key_full
    scale=(rest_delta.length_squared-full_delta.length_squared)/(2*(full_delta.dot(arm_full)-rest_delta.dot(input_arm)))
    assert .10 < scale < .85, (ident,scale)
    input_pin=pivot(f"Hilda{ident}InputPin",rocker+input_arm*scale,link)
    rod(tag+" rocking input arm",world_origin(input_pin),world_origin(link),.014,barsteel,link,8)
    rod(tag+" rocking output arm",world_origin(link),world_origin(output_pin),.014,barsteel,link,8)
    rod(tag+" typebar heel",root,world_origin(tail_pin),.014,barsteel,p,8)
    pin_wire(f"Hilda{ident}KeyWire",bpy.data.objects[f"Hilda{ident}KeyPin"],input_pin,.009)
    pin_wire(f"Hilda{ident}BarWire",output_pin,tail_pin,.009)
    rod(tag+" heel pin",root-tangent*.020,root+tangent*.020,.019,steel,p)

# Local +X follows each slot's tangent. Preserve the children's world rest
# transforms so a single local-axis stroke drives the whole fan in Godot.
bpy.context.view_layer.update()
for p,a in bar_axes:
    child_rest=[(child,child.matrix_basis.copy()) for child in p.children]
    p.rotation_euler.z=a
    for child,home in child_rest:
        child.matrix_basis=Matrix.Rotation(-a,4,'Z') @ home
brass=material("Olympia • tarnished linkage collars",(.40,.32,.17),.65,.38)
# Owner underside views 15–18 show the stepped lever bank and its cross shafts.
for x in (-1.38,1.38):
    box("Base frame rail",(x,-.02,.133),(.087,2.64,.098),dark,frame,.015)
for y,z in ((-.68,.118),(.57,.143),(.99,.18)):
    rod("Underside cross-shaft",(-1.39,y,z),(1.39,y,z),.029,steel,frame,20)
for i in range(len(printing_keys)):
    x=(i-h_slot)*.058
    dz=(i%3)*.009
    p=links[i]
    rod("Lower draw wire",(x,-.64,.127+dz),(x,.50,.158+dz),.009,steel,p,8)
    rod("Escapement-side bellcrank",(x,.50,.158+dz),(x,.77,.301+dz),.019,barsteel,p,8)
    rod("Bellcrank spacer",(x-.014,.57,.143),(x+.014,.57,.143),.050,brass,frame,14)
for i in range(13):
    x=(i-6)*.178
    rod("Rear fork arm",(x,.76,.18),(x,1.06,.29),.014,steel,frame,8)
selector=pivot("HildaColorLever",(1.51,-.96,.55),cover)
box("Color selector tip",(1.51,-.96,.572),(.095,.064,.053),dark,selector)
for side,hand in ((-1,"Left"),(1,"Right")):
    x=side*1.033
    spool=pivot("HildaSpool"+hand,(x,.52,.76),frame)
    rod("Reel spindle",(x,.52,.74),(x,.52,.97),.032,steel,frame,20)
    for z,r,h,m in ((.76,.267,.036,dark),(.796,.19,.066,red),(.862,.19,.066,ribbonblack),(.928,.267,.027,dark)):
        rod("Ribbon reel",(x,.52,z),(x,.52,z+h),r,m,spool,48)
    for index in range(3):
        a=index*math.tau/3
        rod("Reel drive hole",(x+.16*math.cos(a),.52+.16*math.sin(a),.955),
            (x+.16*math.cos(a),.52+.16*math.sin(a),.958),.035,ribbonblack,spool,16)
    rod("Reel retaining nut",(x,.52,.955),(x,.52,.979),.043,steel,spool,20)
    lever=pivot("HildaRibbonReverse"+hand,(side*.712,.64,.85),frame)
    for yy in (.65,.69):
        rod("Reverse guide post",(side*.71,yy,.84),(side*.71,yy,1.062),.014,steel,lever)
    box("Reverse finger tab",(side*.71,.67,1.067),(.088,.084,.022),dark,lever)
    for z,m in ((.797,red),(.858,ribbonblack)):
        pts=[(side*.98,.707,0),(side*.71,.67,.075),(side*.473,.77,.14),
             (side*.237,.873,.17),(side*.10,.91,.176),(0,.91,.176)]
        mesh("Ribbon web",[(xx,yy,z+rise+h) for xx,yy,rise in pts for h in (0,.061)],
             [(i,i+2,i+3,i+1) for i in range(0,10,2)],m,frame)
    rod("Ribbon fork",(side*.13,.88,.88),(side*.10,.91,1.12),.014,steel,frame)
    rod("Ribbon fork lip",(side*.10,.91,1.12),(side*.10,.94,1.12),.014,steel,frame)

# Representative Olympia letter-spacing train. Both inputs bear on the
# transverse bail. The carriage rack and pinion share a pitch of .0254.
ub=pivot("HildaUniversalBar",(0,.69,.32),frame)
rod("Universal contact rail",(-1.28,.77,.301),(1.28,.77,.301),.018,brass,ub)
for x in (-1.27,1.27):
    rod("Universal bail arm",(x,.69,.32),(x,.77,.301),.015,barsteel,ub)
space_link=pivot("HildaSpaceTrip",(1.23,-.35,.28),frame)
rod("Spacebar escapement lever",(1.23,-1.37,.30),(1.23,.77,.285),.014,steel,space_link)
rod("Universal trip finger",(.315,.77,.301),(.315,.954,.325),.014,barsteel,ub)
rod("Trip finger roller",(.299,.954,.325),(.331,.954,.325),.013,brass,ub)
pitch=.0254
teeth=20
pinion_radius=pitch*teeth/math.tau
wheel=pivot("HildaEscapeWheel",(.27,1.02,.52),frame)
def tooth_wheel(name,y,width,radius,tip):
    rings=[]
    for face_y in (y-width/2,y+width/2):
        ring=[]
        for t in range(teeth):
            for fraction,r in ((0,radius),(.32,tip),(.56,tip),(.95,radius)):
                angle=math.tau*(t+fraction)/teeth
                ring.append((.27+r*math.sin(angle),face_y,.52+r*math.cos(angle)))
        rings.append(ring)
    return skin(name,rings,steel,wheel)
# Preserve the fixed side at .9755 and clear the loose dog during a skip.
# Axial fit inferred from modeled travel, not an Olympia measurement.
tooth_wheel("Escapement star wheel",.9604,.0302,.102,.123)
tooth_wheel("Carriage rack pinion",1.06,.03,pinion_radius-.006,pinion_radius+.006)
rod("Escapement spindle",(.27,.925,.52),(.27,1.10,.52),.027,brass,wheel)
rack=pivot("HildaCarriageRack",(0,1.06,.52+pinion_radius),car)
# The cut edge is one continuous mesh along the carriage.
edge=[]
rack_end=57
for t in range(-rack_end,rack_end):
    for f,h in ((0,.006),(.35,-.006),(.55,-.006),(.92,.006)):
        edge.append(((t+f)*pitch,.52+pinion_radius+h))
edge.extend([(rack_end*pitch,.52+pinion_radius+.029),(-rack_end*pitch,.52+pinion_radius+.029)])
skin("Toothed carriage rack",[[(x,y,z) for x,z in edge] for y in (1.04,1.08)],steel,rack)
# Photos 03 and 12: the teeth are cut in the lower edge of a bright plate that
# hangs beneath the platen between the bearing cheeks. Its height is estimated.
rail_x=rack_end*pitch
skin("Polished carriage rail plate",[[(x,1.062,.622),(x,1.080,.622),(x,1.096,.955),(x,1.078,.955)]
     for x in (-rail_x,rail_x)],steel,car,.003)
for s in (-1,1):
    box("Carriage rail end bracket",(s*1.463,1.087,.948),(.05,.05,.05),steel,car,.004)
support=pivot("HildaDogBracket",(.27,1.0,.40),frame)
bracket=[(.158,.328),(.382,.328),(.382,.372),(.325,.398),
         (.307,.527),(.295,.547),(.247,.547),(.234,.522),(.214,.393),(.158,.372)]
skin("Escapement rocker mounting plate",[[(x,y,z) for x,z in bracket] for y in (.990,1.004)],barsteel,support,.003)
rod("Pinion shaft bronze bearing",(.27,.986,.52),(.27,1.011,.52),.034,brass,support,20)
# Olympia SM9 pp.14-15 and SM8/9 pp.18-19, assembly 06/1115-000.2.
# Relative layout fitted to the modeled starwheel, not measured tolerances.
rock=pivot("HildaRocker",(.27,.943,.35),frame)
fixed=pivot("HildaReceivingDog",(.261,.985,.3855),rock)
loose=pivot("HildaHoldingDog",(.27,.954,.356),rock)
def dog_plate(name, outline, front, rear, mat, parent):
    skin(name,[[(x,y,z) for x,z in outline] for y in (rear,front)],mat,parent,.0011)
for x in (.197,.343):
    box("Rocker bearing ear",(x,.965,.35),(.014,.066,.042),barsteel,support,.003)
    rod("Rocker trunnion",(x-.016,.943,.35),(x+.016,.943,.35),.009,steel,support,20)
    rod("Rocker collar",(x-.009,.943,.35),(x+.009,.943,.35),.013,brass,support,20)
box("28 Rocker folded bridge",(.27,.968,.351),(.132,.012,.026),barsteel,rock,.002)
for x in (.211,.329):
    box("28 Rocker cheek",(x,.955,.351),(.009,.039,.024),barsteel,rock,.002)
dog_plate("28 Fixed pallet",[(.256,.35),(.289,.35),(.272,.364),(.2625,.3855),(.259,.3855),(.26,.365)],.98,.989,steel,fixed)
box("Fixed pallet foot",(.272,.976,.352),(.032,.01,.018),barsteel,rock,.001)
dog_plate("26 Loose dog",[(.253,.327),(.268,.318),(.28,.323),(.285,.351),(.284,.368),(.2835,.387),(.2834,.400),(.2795,.400),(.274,.381),(.251,.348)],.949,.959,steel,loose)
rod("24 Spacer",(.27,.959,.356),(.27,.963,.356),.013,brass,rock,24)
rod("25 Shoulder",(.27,.943,.356),(.27,.968,.356),.006,barsteel,rock,20)
rod("25 Bearing screw",(.27,.941,.356),(.27,.949,.356),.015,satin,rock,28)
box("Bearing screw slot",(.27,.9408,.356),(.023,.0006,.0024),dark,rock,0)
box("Trip heel",(.315,.958,.344),(.029,.026,.009),steel,rock,.001)
box("30 Spring anchor plate",(.214,.935,.362),(.009,.012,.045),barsteel,rock,.001)
box("28 Lower tongue",(.247,.968,.329),(.023,.012,.05),barsteel,rock,.002)
box("Seat flange",(.247,1.001,.334),(.026,.02,.009),satin,support,.001)
box("Compression seat",(.247,1.008,.314),(.026,.01,.047),satin,support,.002)
def coil(name, start, end, radius, turns, wire, parent):
    # Local X is the spring axis. The engine follows both seats at runtime.
    root=pivot(name,start,parent)
    span=Vector(end)-Vector(start)
    length=span.length
    rings=[]
    for i in range(turns*14+1):
        u=i/(turns*14)
        angle=u*turns*math.tau
        radial=Vector((0,math.cos(angle),math.sin(angle)))
        axis=Vector((1,0,0))
        center=Vector(start)+axis*(length*u)+radius*radial
        rings.append([center+wire*(radial*math.cos(j*math.tau/8)+axis*math.sin(j*math.tau/8)) for j in range(8)])
    skin(name+" winding",rings,steel,root)
    root.rotation_euler.z=math.atan2(span.y,span.x)
rod("Anchor stud",(.214,.923,.376),(.214,.94,.376),.004,steel,rock)
rod("Loose dog stud",(.276,.923,.376),(.276,.954,.376),.004,steel,loose)
coil("HildaDogSpring",(.214,.928,.376),(.276,.928,.376),.004,13,.00125,rock)
coil("HildaRockerSpring",(.247,.974,.316),(.247,1.003,.316),.008,4,.0011,frame)
# SM9 catalogue, printed plates 10 and 14: right-side bell crank and wire
# operate the rear pull lever and rack-space dog. Pin locations are estimated.
crank=pivot("HildaBackspaceCrank",(1.320,.10,.36),frame)
rod("Backspace key fulcrum pin",(1.295,.10,.36),(1.345,.10,.36),.018,brass,crank)
rod("Backspace bell crank output",(1.320,.10,.36),(1.320,.10,.48),.017,barsteel,crank)
wire=pivot("HildaBackspaceWire",(1.320,.10,.48),frame)
rod("Backspace connecting wire",(1.320,.10,.48),(1.320,.79,.48),.009,steel,wire)
rear=pivot("HildaBackspaceTransfer",(1.210,.79,.48),frame)
rod("Backspace transfer input arm",(1.320,.79,.48),(1.210,.79,.48),.016,steel,rear)
rod("Backspace transfer output arm",(1.210,.79,.48),(1.210,1.05,.48),.016,steel,rear)
pull=pivot("HildaBackspacePull",(1.210,1.05,.48),frame)
rod("Backspace pull lever",(.48,.95,.48),(1.210,1.05,.48),.017,barsteel,pull)
rod("Backspace dog bearing arm",(.48,.95,.48),(.48,1.055,.53),.015,steel,pull)
dog=pivot("HildaBackspaceDog",(.48,1.055,.53),pull)
profile=[(.466,.525),(.494,.522),(.504,.575),(.515,.597),(.509,.605),(.490,.595)]
skin("Rack space dog", [[(x,y,z) for x,z in profile] for y in (1.045,1.066)],brass,dog,.001)
# The spring drum winds the drawband as the carriage moves left.
drum=pivot("HildaDrawDrum",(-1.38,1.16,.47),frame)
rod("Carriage mainspring drum",(-1.38,1.13,.47),(-1.38,1.19,.47),.085,dark,drum,36)
rod("Drum winding index",(-1.38,1.125,.47),(-1.38,1.125,.55),.009,brass,drum)
band=pivot("HildaDrawband",(-1.38,1.16,.555),frame)
box("Tensioned carriage drawband",(-.01,1.16,.555),(2.74,.027,.007),barsteel,band,0)
box("Drawband carriage anchor",(1.36,1.16,.555),(.04,.055,.04),brass,car)

# Carriage left end and return handpiece: compare owner photos 02, 12 and 19.
# Fixed shaft coordinates also register the runtime paper wrap to the platen.
axle_y, axle_z = 1.03, 1.12
roll=pivot("HildaPlatenRoll",(0,axle_y,axle_z),car)
ret=pivot("HildaReturnLever",(-1.515,1.304,1.167),car)
line_selector=pivot("HildaLineSpacingSelector",(-1.443,axle_y,axle_z),car)


def turned(name, profile, parent, materials, segments=128, corrugation=()):
    """Lathe an X-axis part. Rows specify X, radius, rib depth, and surface material."""
    verts=[]
    faces=[]
    for x,r,depth,mat_index in profile:
        for i in range(segments):
            a=math.tau*i/segments
            rr=r+depth*corrugation[i%len(corrugation)] if corrugation else r
            verts.append((x,axle_y+rr*math.cos(a),axle_z+rr*math.sin(a)))
    faces.append(tuple(reversed(range(segments))))
    for j in range(len(profile)-1):
        for i in range(segments):
            a=j*segments+i
            b=j*segments+(i+1)%segments
            faces.append((a,b,b+segments,a+segments))
    faces.append(tuple(range(len(verts)-segments,len(verts))))
    if profile[-1][0]<profile[0][0]:
        faces=[face[::-1] for face in faces]
    ob=mesh(name,verts,faces,materials[0],parent)
    for mat in materials[1:]:
        ob.data.materials.append(mat)
    for poly in ob.data.polygons:
        if 0<poly.index<len(faces)-1:
            ring=(poly.index-1)//segments
            poly.material_index=profile[ring][3]
            poly.use_smooth=True
    ob.data.polygons[-1].material_index=profile[-1][3]
    return ob


rod("Platen axle",(-1.73,axle_y,axle_z),(1.73,axle_y,axle_z),.045,steel,roll,24)
# Photo 12 shows faint, pitch-spaced polished strike tracks on the bare rubber.
wear=material("Olympia polished platen tracks",(.051,.047,.043),.03,.58)
rubber_profile=[(-1.39,.114,0,0),(-1.377,.12,0,0)]
for i in range(75):
    x=(i-37)*.0318
    rubber_profile.extend([(x,.12,0,1),(x+.0022,.1201,0,0)])
rubber_profile.extend([(1.377,.12,0,0),(1.39,.114,0,0)])
turned("Rubber platen",rubber_profile,roll,[rubber,wear],64)
box("Paper table",(0,1.27,1.13),(2.77,.057,.317),base,car,.018)
box("Graduated carriage rail",(0,1.37,1.30),(2.87,.079,.088),ivory,car,.014)
for i in range(81):
    x=(i-40)*.034
    h=.035 if i%5==0 else .019
    box("Pitch index",(x,1.329,1.342-h/2),(.0035,.003,h),dark,car,0)
    if i%10==0:
        text("Carriage scale "+str(i),str(i),(x,1.327,1.284),.032,black,car,math.pi/2)
# The two rubber riders in owner photo 23 sit on a common bright bar.
# Seat their treads against the wrapped sheet at rest, with independent X travel.
bail_y = .982
bail_z = axle_z + math.sqrt((.123+.05)**2 - (bail_y-axle_y)**2)
bail = pivot("HildaPaperBail",(0,1.19,1.115),car)
rod("HildaBailRod",(-1.39,bail_y,bail_z),(1.39,bail_y,bail_z),.014,steel,bail,24)
# Olympia's early SM diagram locates the thumb lever between the right knob
# and the paper-release and all-clear controls at the rear of this cheek.
release=pivot("HildaCarriageRelease",(1.533,1.239,1.196),car)
rod("Right carriage release hinge",(1.477,1.239,1.196),(1.575,1.239,1.196),.025,barsteel,car,24)
skin("Formed right carriage release thumbpiece",[
    [(x,y+k,z) for x,z in ((1.526,1.205),(1.607,1.216),(1.657,1.251),
                          (1.650,1.272),(1.596,1.241),(1.523,1.225))]
    for y,k in ((1.103,0),(1.103,.131))],steel,release,.005)
all_clear=pivot("HildaTabClearAll",(1.56,1.338,1.217),car)
rod("Right-end tabulator clearance axle",(1.526,1.338,1.217),(1.654,1.338,1.217),.017,barsteel,all_clear,20)
box("Right-end tabulator clearance paddle",(1.647,1.338,1.192),(.061,.069,.101),ivory,all_clear,.012)
for s,side in ((-1,"Left"),(1,"Right")):
    x=s*1.48
    # Rear folded carriage cheek tapers to a downward ear around the spindle.
    cheek=[(.811,1.249),(1.015,1.276),(1.307,1.235),(1.333,1.194),
           (1.317,.991),(1.19,.987),(1.103,.943),(.985,.947),(.825,1.040)]
    xs=sorted((s*1.48,s*1.535))
    end=skin(side+" carriage bearing cheek",[[(xx,y,z) for y,z in cheek[::-1]] for xx in xs],steel,car,.012)
    cut(end,rod("Bearing cutter",(xs[0]-.04,axle_y,axle_z),(xs[1]+.04,axle_y,axle_z),.079,dark,car,32))
    rod(side+" spindle bush",(s*1.48,axle_y,axle_z),(s*1.548,axle_y,axle_z),.067,barsteel,car,32)
    # Narrow ivory spindle collar, fluted cream drum, radiused green end insert.
    # All faces of each knob share one mesh so the complete left knob can pull out.
    knob_profile=[(1.52,.054,0,0),(1.614,.055,0,0),(1.622,.127,0,0),
                  (1.628,.139,.001,0),(1.638,.145,.0021,0),(1.769,.145,.0021,0),
                  (1.778,.142,.001,0),(1.781,.139,0,1),(1.784,.135,0,1),
                  (1.789,.124,0,1),(1.792,.096,0,1)]
    turned("HildaPlatenKnob"+side,[(s*x,r,d,m) for x,r,d,m in knob_profile],roll,
           [ivory,sage],240,(0,1,1,0))
    center=s*.63
    rider=pivot("HildaBailRoller"+side,(center,bail_y,bail_z),bail)
    tread=rod(side+" bail rubber tread",(center-.077,bail_y,bail_z),
              (center+.077,bail_y,bail_z),.05,rubber,rider,40)
    soften(tread,.005)
    rod(side+" bail rider sleeve",(center-.085,bail_y,bail_z),
        (center+.085,bail_y,bail_z),.022,barsteel,rider,32)
    rod(side+" bail arm",(s*1.39,bail_y,bail_z),(s*1.39,1.19,1.115),.015,steel,bail)
    rod(side+" bail hinge stud",(s*1.369,1.19,1.115),(s*1.48,1.19,1.115),.023,barsteel,car,24)
    stop=pivot("HildaMarginStop"+side,(s*.99,1.36,1.355),car)
    clasp=pivot("HildaMarginClasp"+side,(s*.99,1.366,1.372),stop)
    box(side+" margin rider saddle",(s*.99,1.361,1.347),(.083,.108,.034),barsteel,stop,.005)
    box(side+" margin rider fixed jaw",(s*.99,1.393,1.369),(.076,.026,.041),steel,stop,.006)
    skin(side+" margin rider sprung jaw",[
        [(x,y,z) for y,z in ((1.303,1.350),(1.306,1.365),(1.326,1.393),
                              (1.349,1.393),(1.354,1.379),(1.343,1.347))]
        for x in sorted((s*.99-.036,s*.99+.036))],steel,clasp,.004)
    mesh(side+" margin pointer",[(s*.99,1.307,1.369),(s*.99-.013,1.306,1.352),
                                (s*.99+.013,1.306,1.352)],[(0,1,2)],red,clasp)
# A toothed wheel shows between the platen and the polished selector sector in 19.
# 36 teeth approximate a half-line detent given the measured roller/pitch ratio.
turned("HildaPlatenRatchet",[(-1.422,.135,.009,0),(-1.391,.135,.009,0)],roll,
       [dark],144,(0,.92,1,0))
rod("Return hinge socket",(-1.515,1.304,1.091),(-1.515,1.304,1.17),.073,steel,car,32)
rod("Return shoulder pin",(-1.515,1.304,1.167),(-1.515,1.304,1.204),.038,barsteel,ret,24)
# One bent sheet runs continuously over the knob, then widens into a long paddle.
# Section positions follow the top-view sweep and the nearly horizontal upper edge
# seen in profile, with a rolled lip on each side of the handpiece.
sections=[(-1.513,1.322,1.190,.085,.022),(-1.515,1.249,1.191,.091,.022),
          (-1.536,1.215,1.209,.086,.027),(-1.567,1.155,1.351,.074,.032),
          (-1.586,1.117,1.407,.077,.027),(-1.60,1.087,1.423,.083,.023),
          (-1.655,.778,1.424,.098,.022),(-1.694,.59,1.424,.118,.022),
          (-1.711,.519,1.424,.120,.022),(-1.772,.12,1.424,.096,.022),
          (-1.845,-.33,1.424,.058,.022),(-1.873,-.453,1.423,.042,.022),
          (-1.876,-.485,1.415,.036,.024)]
def paddle_ring(x,y,z,w,h):
    return [(x-w*.5,y,z-h+.008),(x-w*.46,y,z-h),(x+w*.46,y,z-h),
            (x+w*.5,y,z-h+.008),(x+w*.5,y,z-.005),(x+w*.45,y,z),
            (x-w*.45,y,z),(x-w*.5,y,z-.005)]
skin("Return formed chrome arm",[paddle_ring(*s) for s in sections],steel,ret,.004)
# Owner-confirmed continuous bright metal. The dark area in 02 is a
# reflection on the turned-down flange. Keep its handle ID for picking.
def panel_ring(x,y,top,bottom,thickness):
    return [(x-thickness/2,y,bottom),(x+thickness/2,y,bottom),(x+thickness/2,y,top),(x-thickness/2,y,top)]
panel=[(-1.757,.535,1.405,1.262),(-1.762,.505,1.405,1.236),(-1.807,.12,1.405,1.229),
       (-1.861,-.33,1.405,1.222),(-1.881,-.445,1.404,1.226),(-1.884,-.470,1.400,1.250)]
skin("HildaReturnGrip",[panel_ring(x+.002,y,top+.004,bottom-.006,.022) for x,y,top,bottom in panel],steel,ret,.003)
# Owner photo 19: three burgundy capsule-shaped enamel indexes behind a screw;
# the curled metal selector tab glides above this fixed sector.
wine=material("Olympia engraved index enamel",(.103,.024,.023),0,.47)
def sector_point(x,angle,r):
    return (x,axle_y+r*math.sin(angle),axle_z+r*math.cos(angle))
arc=[math.radians(k) for k in range(-59,46,4)]
profile=[sector_point(-1.48,a,.173) for a in arc]+[sector_point(-1.48,a,.163) for a in reversed(arc)]
skin("Polished line spacing index sector",[[(x,y,z) for _,y,z in reversed(profile)] for x in (-1.485,-1.425)],steel,car,.004)
for idx,a in enumerate((-.19,-.018,.154)):
    pts=[]
    for k in range(16):
        t=k*math.tau/16
        pts.append(sector_point(-1.453+.021*math.cos(t),a+.036*math.sin(t),.174))
    mesh("Line spacing index "+str(idx+1),pts,[tuple(range(len(pts)))],wine,car)
# Flat-head screw normal to the sloping face of the sector.
a=-.585
screw_top=Vector(sector_point(-1.455,a,.175))
normal=Vector((0,math.sin(a),math.cos(a)))
rod("Selector sector retaining screw",screw_top-normal*.009,screw_top,.019,barsteel,car,24)
tangent=Vector((0,math.cos(a),-math.sin(a)))
long_axis=Vector((.014,0,0))+tangent*.004
short_axis=tangent*.002-Vector((.0006,0,0))
mesh("Index screw slot",[screw_top+normal*.001+u*long_axis+v*short_axis
                        for u,v in ((-1,-1),(1,-1),(1,1),(-1,1))],[(0,1,2,3)],black,car)
tongue=[(-1.457,1.038,1.178,.039,.083),(-1.461,1.082,1.274,.042,.036),
        (-1.458,1.087,1.304,.051,.021),(-1.467,1.066,1.323,.055,.016),
        (-1.471,1.043,1.323,.053,.016)]
skin("HildaLineSpacingHandle",[paddle_ring(*s) for s in tongue],steel,line_selector,.004)
guide=material("Olympia • clear line guides",(.93,.91,.85),0,.08)
guide.diffuse_color=(.93,.91,.85,.10)
guide_edge=material("Olympia • amber guide edges",(.62,.36,.10),0,.22)
guide.node_tree.nodes.get("Principled BSDF").inputs["Alpha"].default_value=.10
for side in (-1,1):
    # Owner overhead 004924 shows a shorter left guide. Keep both inner edges.
    width = .40 if side < 0 else .67
    center = side * (.175 + width / 2)
    box("Clear acrylic line guide",(center,.864,1.129),(width,.012,.125),guide,frame,.014)
    # Cut edges carry the amber tint in photos 12 and 19. The faces are clear.
    for dz in (-.0625,.0625):
        box("Line guide amber edge",(center,.864,1.129+dz),(width,.012,.005),guide_edge,frame,.001)
    for dx in (-width/2,width/2):
        box("Line guide amber edge",(center+dx,.864,1.129),(.005,.012,.125),guide_edge,frame,.001)

# Centre mesh origins for direct manipulation and meaningful Blender selection.
for obj in scene.objects:
    if obj.type!='MESH' or not obj.data.vertices or obj.constraints:
        continue
    local_center=sum((Vector(b) for b in obj.bound_box),Vector())/8
    if local_center.length_squared<1e-12:
        continue
    for v in obj.data.vertices:
        v.co-=local_center
    obj.location+=obj.rotation_euler.to_matrix()@local_center

scene.world=bpy.data.worlds.new("Hilda studio world")
scene.world.color=(.23,.23,.23)
camera_data=bpy.data.cameras.new("Owner view")
camera=bpy.data.objects.new("Owner view",camera_data)
scene.collection.objects.link(camera)
camera.location=(1.45,-7.1,4.65)
camera.rotation_euler=(Vector((0,0,1.78))-camera.location).to_track_quat('-Z','Y').to_euler()
camera.data.type='ORTHO'
camera.data.ortho_scale=5.25
scene.camera=camera
for a in bpy.context.screen.areas:
    if a.type=='VIEW_3D':
        space=a.spaces.active
        space.region_3d.view_perspective='CAMERA'
        space.shading.color_type='TEXTURE'
scene.render.engine='BLENDER_WORKBENCH'
shading=scene.display.shading
shading.color_type='TEXTURE'
shading.light='STUDIO'
shading.show_shadows=True
shading.show_cavity=True
shading.cavity_type='WORLD'
scene.render.resolution_x,scene.render.resolution_y,scene.render.resolution_percentage=930,900,100
scene.render.film_transparent=False
scene.render.filepath=str(Path(tempfile.gettempdir())/'hilda-model'/'Hilda preview.png')
Path(scene.render.filepath).parent.mkdir(exist_ok=True)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "Hilda - Olympia SM9 De Luxe.blend"))
bpy.ops.export_scene.gltf(filepath=str(APP/"Hilda.glb"),export_format='GLB',export_apply=True,
                          export_cameras=False,export_lights=False,export_animations=False)
bpy.ops.render.render(write_still=True)
