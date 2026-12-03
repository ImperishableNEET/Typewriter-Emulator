"""IBM Selectric service manual PDF pp. 107–109, 133. Reconstructed stations
and dimensions in cm. The two nylon shoes act on the same spring winding.
"""
def build_carrier_return():
    group("Carrier return cord and shutoff")
    y, z = 3.5, 7.8
    arbor = fixed_joint("SerenaReturnClutch",(15,y,z))
    mounted(shaft("Return driving arbor",(15.1,y,z),.53,1.9,steel),arbor)
    mounted(shaft("Torque limiter hub",(13.8,y,z),.68,.76,alloy),arbor)
    mounted(box("Limiter spring anchor",(13.85,y,z+.65),(.22,.19,.20),steel,.03),arbor)
    pinion = fixed_joint("SerenaReturnPinion",(16.65,y,z))
    mounted(shaft("Return pinion hub",(15.97,y,z),.52,.86,steel),pinion)
    mounted(shaft("Return pinion teeth",(16.65,y,z),.83,.58,alloy,flutes=18),pinion)
    def spring(name,x,length,radius,turns):
        wire=bpy.data.curves.new(name,'CURVE')
        wire.dimensions='3D'
        wire.bevel_depth=.068
        wire.bevel_resolution=2
        spline=wire.splines.new('POLY')
        spline.points.add(turns*24)
        for i,p in enumerate(spline.points):
            angle=2*pi*i/24
            p.co=(x+length*i/(turns*24),y+radius*cos(angle),z+radius*sin(angle),1)
        obj=finish(bpy.data.objects.new(name,wire),name,alloy)
        if name == "SerenaReturnWinding":
            bpy.ops.object.select_all(action='DESELECT')
            obj.select_set(True)
            bpy.context.view_layer.objects.active=obj
            bpy.ops.object.convert(target='MESH')
            obj.shape_key_add(name="Free pinion clearance")
            grip=obj.shape_key_add(name="Shoe tightens free coils on pinion")
            for vertex in grip.data:
                factor=max(0,min(1,(vertex.co.x-15.55)/.45))
                scale=1-.065*factor
                vertex.co.y=y+(vertex.co.y-y)*scale
                vertex.co.z=z+(vertex.co.z-z)*scale
        mounted(obj,arbor)
    spring("Torque limiter winding",13.98,.91,.60,5)
    spring("SerenaReturnWinding",15.03,1.23,.60,7)
    shoe=fixed_joint("SerenaReturnShoe",(15.94,4.65,8.70))
    beam("Return shoe actuating arm",(15.94,4.65,8.70),(15.94,3.60,8.60),.25,.20,steel,shoe)
    mounted(box("Nylon return shoe",(15.94,3.59,8.58),(.49,.38,.19),ivory,.06),shoe)
    cam=fixed_joint("SerenaReturnCam",(18.12,y,z))
    cam_profile=[]
    for i in range(72):
        a=2*pi*i/72
        r=.79+.19*cos(a)
        cam_profile.append((y+r*cos(a),z+r*sin(a)))
    mounted(section("Single lobe carrier return operational cam",17.94,18.30,cam_profile,steel,.03),cam)
    mounted(box("Operational cam timing mark",(18.32,y+.44,z),(.04,.34,.08),ivory,.01),cam)
    follower=fixed_joint("SerenaReturnFollower",(18.12,5.28,8.23))
    beam("Return cam follower arm",(18.12,5.28,8.23),(18.12,4.48,7.92),.20,.20,alloy,follower)
    mounted(shaft("Follower roller",(18.12,4.51,7.90),.22,.37,steel),follower)
    beam("Operational latch pull-down",(18.12,4.94,8.13),(17.82,4.94,7.48),.15,.16,steel,follower)
    latch=fixed_joint("SerenaReturnLatch",(17.82,4.65,8.70))
    mounted(shaft("Return clutch latch shaft",(16.89,4.65,8.70),.12,2.12,steel),latch)
    beam("Return clutch latch hook",(17.82,4.65,8.70),(17.82,4.94,7.48),.23,.29,alloy,latch)
    mounted(box("Latch lip",(17.82,4.80,7.50),(.31,.42,.19),steel,.03),latch)
    keeper=fixed_joint("SerenaReturnKeeper",(17.82,5.46,7.41))
    beam("Return latch keeper",(17.82,5.46,7.41),(17.82,4.81,7.36),.26,.17,steel,keeper)
    link=fixed_joint("SerenaReturnLink",(17.82,-3.64,8.75))
    beam("Unlatching link",(17.82,-3.64,8.75),(17.82,5.46,7.41),.13,.14,alloy,link)
    trip=fixed_joint("SerenaReturnOverbank",(17.82,-4.02,8.75))
    beam("Overbank bellcrank",(17.82,-3.64,8.75),(17.82,-4.02,8.75),.23,.20,steel,trip)
    beam("Overbank guide follower",(17.82,-4.02,8.75),(17.30,-4.02,9.09),.21,.19,steel,trip)
    attach(box("Margin rack overbank guide",(17.45,-4.04,9.12),(.37,.44,.57),alloy,.04),margin_rack)
    pawl=joint("SerenaReturnEscapementPawl",(0,-1.38,8.41))
    # Taper the working nose to fit the narrowest (12 CPI) tooth space.
    # Its right flank meets the selected rack tooth at x=.36.
    outline=[(-.10,-1.38),(.09,-1.33),(.25,-1.74),(.36,-2.04),
             (.36,-2.16),(.325,-2.16),(.20,-1.94),(-.09,-1.52)]
    vertices=[(x,y,z) for z in (8.285,8.375) for x,y in outline]
    n=len(outline)
    faces=[tuple(range(n)),tuple(range(n,2*n))]
    faces.extend((i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n))
    mounted(mesh("Escapement pawl working finger",vertices,faces,steel,.008),pawl)
    drum=fixed_joint("SerenaReturnDrum",(16.65,5.45,7.80))
    for name,cy,r,width,material,teeth in [
            ("Escapement drum face gear",4.25,1.17,.44,alloy,34),
            ("Cord drum barrel",5.45,.86,1.74,steel,0),
            ("Front cord flange",4.65,.97,.13,alloy,0),
            ("Rear cord flange",6.25,.97,.13,alloy,0)]:
        obj=shaft(name,(16.65,cy,7.80),r,width,material,'Z',flutes=teeth)
        obj.rotation_euler.x=radians(90)
        mounted(obj,drum)
    mounted(box("Drum cord anchor",(16.65,5.56,8.67),(.20,.27,.12),gold,.025),drum)
    cord=mat("Waxed return cord",(.40,.32,.18),.12)
    path=fixed_joint("SerenaReturnCordPath",(0,0,0))
    def span(name,a,b):
        a,b=Vector(a),Vector(b)
        o=shaft(name,(a+b)/2,.058,(b-a).length,cord,'Z')
        o.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler()
        mounted(o,path)
    left=-18.0
    radius=.48
    for name,cy in [("Rear",5.50),("Front",.48)]:
        wheel=fixed_joint("SerenaReturnPulley"+name,(left,cy,8.66))
        for h,r in [(-.09,.56),(0,radius),(.09,.56)]:
            mounted(shaft(name+" corner pulley",(left,cy,8.66+h),r,.10,steel if h==0 else alloy,'Z'),wheel)
        mounted(box("Sheave screw slot",(left+.16,cy,8.83),(.30,.06,.035),black,.01),wheel)
        # Outer quadrant follows the sheave groove between tangent runs.
        start=pi/2 if name=="Rear" else pi
        for k in range(8):
            a=start+k*pi/16
            b=a+pi/16
            span(name+" cord wrap",(left+radius*cos(a),cy+radius*sin(a),8.66),(left+radius*cos(b),cy+radius*sin(b),8.66))
    span("Return cord from drum",(16.65,5.98,8.66),(left,5.98,8.66))
    span("Return cord between corner pulleys",(left-radius,5.50,8.66),(left-radius,.48,8.66))
    run=fixed_joint("SerenaReturnCordRun",(left,0,8.66))
    mounted(shaft("Return cord to carrier",(left+9,0,8.66),.058,18,cord),run)
    mounted(box("Carrier return cord clamp",(0,0,8.66),(.30,.27,.28),alloy,.04),carrier)
    run.scale.x=13/18  # Source carrier rests at x=-5.
build_carrier_return()
