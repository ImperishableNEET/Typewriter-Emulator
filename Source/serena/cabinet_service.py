"""Level 3 cover hardware, after the operator controls are built.

IBM service manual PDF p. 265 gives the operating sequence. Adjustment parts
manual PDF p. 70 identifies the castings and stamped hardware. Pivot centers,
lever shapes and working angles are estimated to fit Serena's existing case.
"""

def build_cabinet_service():
    group("Cabinet service hardware")
    table = empty("SerenaPaperTable", (0, 12.0, 13.65))
    # The guide, existing numerals and edge clip previously sat on the shell
    # (which has its origin at world zero). Move the complete graduated lip.
    for obj in list(shell.children):
        if (obj == edge_guide or obj.name in ("Paper guide and rear scale", "Paper guide graduations")
                or (obj.type == 'FONT' and abs(obj.location.y - 11.532) < .001)):
            attach(obj, table)
    attach(section("Formed paper table lip", -19.44, 19.44,
                   [(11.91, 13.7), (12.10, 13.7), (12.10, 16.04),
                    (11.96, 16.10), (11.91, 15.93)], black, .04), table)
    for x in (-17.9, 17.9):
        attach(shaft("Paper table hinge knuckle", (x, 12, 13.65), .23, 1.15, alloy), table)
        attach(shaft("Paper table hinge pin", (x, 12, 13.65), .13, 1.65, steel), shell)
    # Clearance pocket behind the table for its rearward swing.
    cut(rear, "Paper table swing clearance", (0, 13.72, 15.05), (39.24, 2.2, 3.3))
    attach(table, shell)
    attach(pivot, shell)
    for obj in list(scene.objects):
        if obj.parent is None and (obj == scale or obj.name in ("10-pitch graduations", "12-pitch graduations")
                or (obj.type == 'FONT' and abs(obj.location.y + 4.289) < .001)
                or obj.name.startswith(("Spacing detent mark", "Recessed lever bed", "Line finder slot bed"))
                or (obj.type == 'FONT' and obj.location.x < -22 and obj.location.z > 16)):
            attach(obj, shell)

    for sign, side in ((-1, "Left"), (1, "Right")):
        x = sign * 19.12
        lever = empty("SerenaCase" + side + "Release", (x, 9.62, 10.5))
        attach(section("Center cover release arm", x-.13, x+.13,
                       [(9.27,10.53), (9.52,10.30), (9.85,10.41), (10.23,12.52),
                        (10.63,12.83), (10.49,13.12), (9.86,12.84)], steel, .04), lever)
        attach(box("Center cover release grip", (x, 10.42, 12.94), (.70,.74,.30), keys), lever)
        attach(shaft("Center cover release stud", (x,9.62,10.5), .18,.64, alloy), shell)
        attach(lever, shell)

        stop = bpy.data.objects["Serena" + side + "MarginStop"]
        lift = empty("Serena" + side + "MarginLift", (0,.08,.18))
        # The stop and its lift share a sliding carriage. Rotate the grip alone.
        for obj in list(stop.children):
            if obj.name.startswith("Margin setting finger grip"):
                attach(obj, lift)
        lift.parent = stop

    pointer = joint("SerenaPointerLift", (0,-3.99,10.92))
    red_tip = bpy.data.objects["Red carrier position pointer"]
    red_tip.parent = pointer
    red_tip.location -= origins[pointer]
    mounted(section("Pointer lifting tongue", -.17,.17,
                    [(-4.58,10.86),(-4.58,10.98),(-4.02,11.03),
                     (-3.87,10.93),(-3.99,10.83)], steel,.025), pointer)

    # The painted pan has a narrow seam below the casting. Its rear centre
    # is open for the grille. Each ring follows the bowed keyboard apron.
    pan_skin = []
    for level, half_width, front, back, front_z, back_z in (
        (0, 21.65, -16.50, 16.78, .64, .64),
        (1, 23.45, -18.25, 17.81, 1.28, 2.12),
        (2, 24.06, -18.62, 18.15, 1.96, 3.29)):
        pan_skin.extend([(u*half_width, front+.92*u**4, front_z) for u in stations])
        pan_skin.extend([(half_width,back-.19,back_z), (5.8,back,back_z),
                         (-5.8,back,back_z),(-half_width,back-.19,back_z)])
    n = len(stations)+4
    skin_faces = []
    for ring in range(2):
        for i in range(n):
            if i == len(stations)+1:
                continue
            j = (i+1)%n
            skin_faces.append((ring*n+i,ring*n+j,(ring+1)*n+j,(ring+1)*n+i))
    skin = mesh("Painted lower pan return",pan_skin,skin_faces,blue,.07)
    attach(skin,pan)
    # Recessed slats follow the pan's rear bevel, below the blue cover.
    grille = empty("SerenaVentGrille", (0,17.56,1.98))
    for i in range(9):
        z = .78+i*.293
        y = 16.77+(z-.64)*.51
        slat = box("Rear grille louvre",(0,y,z),(11.59,.34,.14),keys,.025)
        slat.rotation_euler.x = radians(-23)
        attach(slat,grille)
    for x in (-5.67,5.67):
        stile = box("Vent grille stile",(x,17.46,1.99),(.23,.25,2.94),black,.035)
        stile.rotation_euler.x = radians(-27)
        attach(stile,grille)
        attach(box("Grille locating tongue",(x,16.76,.70),(.24,.23,.34),black),grille)
        attach(box("Grille socket",(x,16.60,.69),(.52,.30,.26),alloy),pan)
    # The cord rises from the lower central relief and bends left in rear view.
    cable = bpy.data.curves.new("Rear mains lead", 'CURVE')
    cable.dimensions = '3D'
    cable.bevel_depth = .22
    cable.bevel_resolution = 4
    spline = cable.splines.new('BEZIER')
    path = [(0,17.19,1.02),(0,18.25,1.24),(.18,19.03,2.35),
            (1.25,19.54,3.45),(3.17,19.77,3.56),(8.1,20.27,2.34),
            (15.3,21.72,1.51),(25.4,24.36,.25)]
    spline.bezier_points.add(len(path)-1)
    for point, co in zip(spline.bezier_points,path):
        point.co = co
        point.handle_left_type = point.handle_right_type = 'AUTO'
    cord = finish(bpy.data.objects.new("Rear mains cord",cable),"Rear mains cord",rubber)
    attach(cord,pan)

    # A frame under a rear pivot leaves all component design coordinates
    # intact. Pan, detached cabinet and grille are independent of the chassis.
    hinge = empty("SerenaChassisTilt", (0,13.7,3.25))
    frame = empty("SerenaChassisFrame", (0,0,0))
    attach(frame, hinge)
    for x in (-18.55,18.55):
        attach(section("Lower cover pivot cradle", x-.46,x+.46,
                       [(12.72,1.45),(14.62,1.45),(14.45,3.52),(14.13,3.80),
                        (13.30,3.80),(12.95,3.46)], alloy,.10),pan)
        axle = shaft("Chassis trunnion pin",(x,13.70,3.25),.33,1.42,steel)
        axle.parent = frame
    grip = empty("SerenaChassisGrip", (0,-13.9,3.72))
    attach(box("Front chassis crossmember",(0,-13.9,3.72),(35.8,.74,.70),alloy,.11),grip)
    for x in (-17.38,17.38):
        attach(box("Front frame return",(x,-11.02,3.74),(.73,6.11,.68),alloy,.10),grip)
    lower = empty("SerenaBottomRelease", (18.55,-11.5,2.10))
    attach(section("Lower cover catch arm",18.38,18.72,
                   [(-11.76,2.10),(-11.54,1.87),(-11.27,2.05),(-11.24,4.21),
                    (-11.66,4.38),(-11.90,4.24),(-11.59,3.96)],steel,.05),lower)
    attach(box("Lower cover release handle",(18.55,-11.72,4.28),(.85,.78,.28),keys),lower)
    attach(lower,pan)
    # At this point the studio collection has not yet been constructed.
    for obj in list(scene.objects):
        if obj.parent is None and obj not in (hinge, shell, pan, grille):
            obj.parent = frame

build_cabinet_service()
