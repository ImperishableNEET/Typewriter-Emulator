"""Serena keyboard release and cycle clutch, reconstructed from IBM service
manual PDF pp. 12–13 (figs. 5–8) and 24 (figs. 8–9). The separate check
ratchet follows the Level 1 illustration. The dimensions, stations and tool
outline are estimated. The manual lists the hand cycling wheel on PDF p. 3.
"""
def build_cycle_clutch():
    group("Cycle clutch and keyboard release")
    y, z = 3.5, 7.8
    # The original spindle proxy spanned both shafts. Split at the pulley:
    # its left half cycles, while the right hand shaft follows the drive hub.
    spindle = bpy.data.objects["Cycle shaft steel spindle"]
    spindle.scale.x = 27.55 / 38.2
    spindle.location.x = -5.325
    for collar in list(cycle_shaft.children):
        if collar.name.startswith("Drive collar") and collar.location.x > 0:
            world_x = collar.location.x
            collar.parent = clutch_pulley
            collar.location.x = world_x - 9.32
    mounted(shaft("Operational shaft", (14.91,y,z), .30,11.20,alloy),clutch_pulley)
    mounted(shaft("Cycle pulley driving arbor",(8.43,y,z),.56,1.32,steel),clutch_pulley)
    attach(shaft("Cycle clutch split clamp",(7.13,y,z),.77,.46,alloy),cycle_shaft)
    attach(shaft("Clamp screw head",(7.13,y+.53,z+.53),.13,.20,steel,'Z'),cycle_shaft)

    sleeve = fixed_joint("SerenaCycleClutchSleeve",(8.26,y,z))
    # A pair of diametrically opposed shoulders catches the latch at alternate
    # half turns. Leave the inboard spring winding visible beside the sleeve.
    def stepped_disk(name,x,width,rise,base,material,parent,phase):
        yz = []
        for i in range(96):
            angle = pi + i*2*pi/96 + phase
            r = base + rise*(1 - (i%48)/47)
            yz.append((y + r*cos(angle), z + r*sin(angle)))
        obj = section(name,x-width/2,x+width/2,yz,material,.012)
        return attach(obj,parent)

    stepped_disk("Cycle sleeve with opposed latch shoulders",8.65,.54,.22,.65,alloy,sleeve,0)
    wire = bpy.data.curves.new("Cycle clutch helical spring",'CURVE')
    wire.dimensions = '3D'
    wire.bevel_depth = .058
    wire.bevel_resolution = 2
    points = [(7.28+i/160*1.16,y+.66*cos(i*pi/10),z+.66*sin(i*pi/10)) for i in range(161)]
    points.append((8.44,y+.78,z))
    spline = wire.splines.new('POLY')
    spline.points.add(len(points)-1)
    for p,xyz in zip(spline.points,points):
        p.co = (*xyz,1)
    spring = finish(bpy.data.objects.new("SerenaClutchWinding",wire),"SerenaClutchWinding",steel)
    bpy.ops.object.select_all(action='DESELECT')
    spring.select_set(True)
    bpy.context.view_layer.objects.active = spring
    bpy.ops.object.convert(target='MESH')
    spring.shape_key_add(name="Resting clearance")
    gripping = spring.shape_key_add(name="Grip driving arbor")
    # Fig. 6: the clamped end stays fixed; the arbor end wraps down.
    # The free-state clearance and the small wind-up angle are estimates.
    for point in gripping.data:
        x,py,pz = point.co
        fraction = max(0, min(1, (x-7.62)/.36))
        angle = radians(2)*fraction
        scale = 1 - (.042/.66)*fraction
        dy,dz = py-y,pz-z
        point.co.y = y+scale*(dy*cos(angle)-dz*sin(angle))
        point.co.z = z+scale*(dy*sin(angle)+dz*cos(angle))
    attach(spring,cycle_shaft)
    cam = [(y+(.83-.13*cos(2*a))*cos(a),z+(.83-.13*cos(2*a))*sin(a))
           for a in (2*pi*i/80 for i in range(80))]
    attach(section("Nylon latch restoring cam",7.34,7.58,cam,ivory,.02),cycle_shaft)
    latch = fixed_joint("SerenaCycleClutchLatch",(8.2,2.54,8.56))
    mounted(section("Cycle latch and restoring extension",8.45,8.71,
        [(2.06,6.76),(2.35,6.74),(2.81,7.79),(2.65,7.85),(2.70,8.45),
         (3.38,8.77),(3.63,8.68),(3.69,8.88),(3.38,9.02),(2.42,8.71)],steel,.028),latch)
    mounted(shaft("Latch restoring stud",(7.98,3.50,8.81),.11,1.26,steel),latch)
    bracket = fixed_joint("SerenaCycleLatchBracket",(8.2,2.54,8.56))
    mounted(section("Cycle latch mounting bracket",7.84,8.05,
        [(1.80,6.48),(2.14,6.48),(2.77,8.53),(2.64,8.77),(2.37,8.73)],alloy,.028),bracket)
    mounted(shaft("Cycle latch pivot",(8.28,2.54,8.56),.14,.94,steel),bracket)

    link = fixed_joint("SerenaCycleClutchLink",(8.2,2.20,6.83))
    mounted(section("Formed cycle clutch latch link",8.10,8.28,
        [(-9.15,3.48),(-8.97,3.92),(-3.85,3.90),(-2.7,4.24),
         (.83,6.63),(2.23,7.02),(2.38,6.87),(2.24,6.70),(.92,6.36),
         (-2.56,3.99),(-3.80,3.63),(-8.81,3.64),(-8.98,3.43)],steel,.023),link)
    mounted(shaft("Cycle latch link pin",(8.37,2.20,6.83),.13,.66,alloy),latch)
    pawl = joint("SerenaCycleLatchPawl",(8.2,-8.4,3.72),link)
    mounted(section("Keyboard cycle latch pawl",7.86,8.06,
        [(-9.27,3.23),(-8.96,3.24),(-8.92,3.42),(-8.41,3.60),
         (-7.77,3.95),(-7.77,4.11),(-8.50,3.87),(-9.24,3.60)],alloy,.018),pawl)
    mounted(shaft("Latch pawl pivot pin",(8.12,-8.4,3.72),.11,.44,steel),pawl)
    mounted(box("Fixed cycle latch keeper",(7.97,-9.31,3.47),(.40,.15,.77),steel,.023),bracket)
    bail = bpy.data.objects["SerenaSelectorBailCommon"]
    beam("Cycle bail operating finger",(7.97,-8.18,3.88),(7.97,-7.82,4.08),.15,.12,steel,bail)
    # IBM service PDF p.25 fig.11. The offset portion of the transverse
    # lockout wire lies immediately beneath the latch pawl extension at OFF.
    lockout = fixed_joint("SerenaClutchLockout",(0,-8.90,3.22))
    grip = joint("SerenaClutchLockoutGrip",(12.42,-8.45,3.48),lockout)
    mounted(shaft("Accessible jog of keyboard lockout bail",(12.42,-8.45,3.48),.135,1.70,steel),grip)
    rod_path = [(-13.30,-8.90,3.22),(-12.96,-8.90,3.22),
                (-12.50,-9.80,4.35),(-12.17,-9.80,4.35),
                (-11.75,-8.48,3.44),(8.95,-8.48,3.44),
                (9.32,-8.92,3.19),(10.84,-8.92,3.19),
                (11.57,-8.45,3.48)]
    rod_end = [(13.27,-8.45,3.48),(13.91,-8.90,3.22),
               (15.30,-8.90,3.22),(15.47,-9.48,3.45)]
    for row in (rod_path,rod_end):
        for a,b in zip(row,row[1:]):
            beam("Bent keyboard lockout bail",a,b,.16,.16,steel,lockout)
    for x in (-13.30,13.95):
        mounted(shaft("Lockout bail pivot bush",(x,-8.90,3.22),.23,.24,alloy),bracket)
    mounted(shaft("Cycle latch pawl lockout extension",(8.21,-8.48,3.64),.12,.82,steel),pawl)

    # The power rocker bears on the forward end of the switch link. Its
    # downturned arm connects to the right-end crank on the lockout bail.
    beam("Switch lever linkage",(15.47,-9.48,3.45),(15.47,-12.12,4.92),.13,.15,alloy,lockout)
    switch = bpy.data.objects["SerenaPowerSwitch"]
    arm = box("Power rocker operating arm",(0,0,0),(.18,.34,1.39),steel,.03)
    arm.parent = switch
    arm.location = (0,.13,-1.09)
    interlock = fixed_joint("SerenaLockoutInterposer",(-12.5,-10.50,4.15))
    mounted(section("Left line lock interposer blade",-12.61,-12.39,
        [(-10.72,4.06),(-10.68,4.29),(-10.45,4.39),(-9.95,4.29),
         (-9.77,4.28),(-8.09,4.63),(-6.80,4.80),(-6.73,5.05),
         (-6.52,5.05),(-6.43,4.59),(-8.04,4.40),(-9.81,4.06)],steel,.022),interlock)
    mounted(shaft("Line lock interposer pivot",(-12.50,-10.50,4.15),.13,.68,alloy),bracket)
    # The compensator is a slotted tube. The open crown exposes its row
    # of closely spaced steel balls to the interposer lugs (p.22 fig.4).
    verts, faces = [], []
    for x in (-12.95,12.95):
        for radius in (.251,.29):
            for i in range(33):
                a = radians(112 + i*316/32)
                verts.append((x,-6.62+radius*cos(a),4.64+radius*sin(a)))
    for i in range(32):
        for lo,hi in ((0,33),(66,99),(0,66),(33,99)):
            faces.append((lo+i,lo+i+1,hi+i+1,hi+i))
    for i in (0,32):
        faces.append((i,33+i,99+i,66+i))
    mounted(mesh("Slotted selector compensator tube",verts,faces,alloy),bracket)
    # Batch ball surfaces in one mesh, retaining a separate sliding joint.
    verts, faces = [], []
    for i in range(53):
        center = -12.69+i*.485
        offset = len(verts)
        for latitude in range(9):
            lat = -pi/2+latitude*pi/8
            for longitude in range(12):
                ang = longitude*pi/6
                verts.append((center+.241*sin(lat),-6.62+.241*cos(lat)*cos(ang),
                              4.64+.241*cos(lat)*sin(ang)))
        for j in range(8):
            for k in range(12):
                n = (k+1)%12
                faces.append(tuple(offset+v for v in (12*j+k,12*j+n,12*(j+1)+n,12*(j+1)+k)))
    balls = fixed_joint("SerenaCompensatorBalls",(0,-6.62,4.64))
    mounted(mesh("Selector compensator steel balls",verts,faces,steel),balls)
    # Short upturned lug on the modeled character interposer enters the
    # corresponding slot in the compensator at the lower end of its stroke.
    mounted(section("Character compensator tongue",key_x-.085,key_x+.085,
        [(-7.15,4.48),(-6.85,4.48),(-6.79,4.91),(-6.52,4.91),
         (-6.51,5.03),(-6.89,5.14)],steel,.014),interposer)

    # Captive extension spring and hooked ends run between the fixed anchor
    # and the link nose, beneath the front end of the keyboard.
    spring_wire = bpy.data.curves.new("Keyboard release extension spring",'CURVE')
    spring_wire.dimensions = '3D'
    spring_wire.bevel_depth = .028
    spring_wire.bevel_resolution = 1
    path = [(8.19,-10.55,3.42),(8.19,-10.40,3.40)]
    path += [(8.19+.085*cos(i*pi/6),-10.37+i/108*.95,3.4+.085*sin(i*pi/6)) for i in range(109)]
    path += [(8.19,-9.28,3.40),(8.19,-9.05,3.53)]
    spline = spring_wire.splines.new('POLY')
    spline.points.add(len(path)-1)
    for point,xyz in zip(spline.points,path):
        point.co = (*xyz,1)
    spring_anchor = (8.19,-10.55,3.42)
    spring = fixed_joint("SerenaCycleReleaseSpring",spring_anchor)
    mounted(shaft("Release spring anchor pin",spring_anchor,.12,.49,steel),bracket)
    mounted(box("Release spring frame ear",(8.38,-10.55,3.55),(.12,.27,.47),alloy,.02),bracket)
    mounted(finish(bpy.data.objects.new("Release link extension spring",spring_wire),"Release link extension spring",steel),spring)
    check = fixed_joint("SerenaCycleCheckPawl",(-17.6,3.99,9.05))
    stepped_disk("Level 1 cycle shaft check ratchet",-17.60,.32,.20,.81,alloy,cycle_shaft,-pi/2)
    mounted(section("Cycle shaft detent check pawl",-17.78,-17.43,
        [(3.35,8.65),(3.50,8.58),(3.57,8.77),(4.15,8.87),(4.18,9.12),
         (3.96,9.23),(3.70,9.04),(3.37,8.89)],steel,.020),check)
    mounted(shaft("Check pawl pivot",(-17.60,3.99,9.05),.13,.59,steel),bracket)
    tool = fixed_joint("SerenaHandCycleWheel",(21.40,y,z))
    mounted(shaft("Hand cycle wheel socket",(20.82,y,z),.40,1.18,steel),tool)
    wheel = ring("Hand cycle finger rim",(21.40,y,z),1.49,.19,black,tool)
    wheel.rotation_euler.y = pi/2
    for i in range(3):
        a = i*2*pi/3
        beam("Service wheel spoke",(21.40,y,z),(21.40,y+1.45*cos(a),z+1.45*sin(a)),.17,.23,alloy,tool)
    mounted(shaft("Service wheel center",(21.40,y,z),.43,.52,black,flutes=24),tool)

build_cycle_clutch()
