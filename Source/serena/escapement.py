"""Switch-pitch rack, print trip and opposed cord drive, IBM service PDF pp. 71, 77-83."""
def build_escapement():
    group("Single character escapement")
    rack = fixed_joint("SerenaEscapeRack", (0,-2.32,8.33))
    mounted(shaft("Switch pitch rack core",(0,-2.32,8.33),.12,37,steel),rack)
    for pitch,side in [(12,1),(10,-1)]:
        step=2.54/pitch
        verts,faces=[],[]
        for i in range(-int(18/step),int(18/step)+1):
            x=i*step+.36
            offset=len(verts)
            for h in [-.06,.06]:
                for dx,r in [(0,.09),(step*.88,.09),(step*.62,.22),(0,.22)]:
                    verts.append((x+dx,-2.32+side*r,8.33+h))
            faces.extend(tuple(offset+j for j in face) for face in [(0,1,2,3),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)])
        mounted(mesh(f"{pitch} CPI escapement teeth",verts,faces,alloy),rack)
    torque=fixed_joint("SerenaEscapeTorque",(0,-1.52,8.05))
    mounted(box("Escapement torque bar",(0,-1.52,8.24),(36.2,.12,.40),steel,.025),torque)
    cam=fixed_joint("SerenaEscapeCam",(16.8,-6.2,6.65))
    profile=[]
    for i in range(96):
        a=2*pi*i/96
        r=.54+.20*max(0,cos(2*(a-.72*pi)))**4
        profile.append((-6.2+r*cos(a),6.65+r*sin(a)))
    mounted(section("Filter shaft escapement cam",16.66,16.94,profile,alloy,.02),cam)
    follower=fixed_joint("SerenaEscapeFollower",(16.8,-5.14,6.55))
    beam("Escapement follower arm",(16.8,-5.14,6.55),(16.8,-5.65,6.94),.16,.17,steel,follower)
    mounted(shaft("Trip follower roller",(16.8,-5.65,6.94),.15,.28,alloy),follower)
    link=fixed_joint("SerenaEscapeLink",(16.8,-5.14,6.75))
    beam("Escapement trip link",(16.8,-5.14,6.75),(16.8,-1.45,7.80),.10,.10,alloy,link)
    trigger=fixed_joint("SerenaEscapeTrigger",(16.8,-1.35,8.16))
    beam("Trigger lever",(16.8,-1.45,7.80),(16.8,-1.57,8.44),.16,.15,steel,trigger)
    anchor=fixed_joint("SerenaEscapeFrame",(0,0,0))
    mounted(shaft("Knockoff screw",(17.00,-1.51,8.35),.11,.33,alloy),anchor)
    drum=bpy.data.objects["SerenaReturnDrum"]
    for y,r,w,name in [(7,.86,.82,"Escapement cord drum"),(6.56,.96,.10,"Escapement flange"),(7.45,.96,.1,"Escapement flange"),(8.8,.16,3.0,"Common spring arbor")]:
        obj=shaft(name,(16.65,y,7.80),r,w,alloy,'Z')
        obj.rotation_euler.x=pi/2
        mounted(obj,drum)
    # Flat clock spring shown in section, with outer end clamped to frame.
    verts,faces=[],[]
    for i in range(221):
        a=i*2*pi/44
        r=.20+1.19*i/220
        for dy,dr in [(-.18,-.018),(-.18,.018),(.18,.018),(.18,-.018)]:
            verts.append((16.65+(r+dr)*cos(a),9.56+dy,7.80+(r+dr)*sin(a)))
        if i:
            for j in range(4):
                n=(j+1)%4
                faces.append((4*i+j,4*i+n,4*i-4+n,4*i-4+j))
    spring=mounted(mesh("SerenaEscapeSpring",verts,faces,steel),anchor)
    spring.shape_key_add(name="Right bank")
    wound=spring.shape_key_add(name="Left bank")
    # The outer tang stays in its seat while the strip packs toward the arbor.
    for i,vertex in enumerate(wound.data):
        fraction=(i//4)/220
        change=.23*sin(pi*fraction)
        angle=fraction*10*pi
        vertex.co.x-=change*cos(angle)
        vertex.co.z-=change*sin(angle)
    mounted(box("Spring outer anchor",(18.05,9.56,7.80),(.15,.49,.30),alloy),anchor)
    pulley=fixed_joint("SerenaEscapePulley",(18.3,6.55,8.66))
    radius=.45
    # Elongated path over a guide and tension pulley uses two quarter-turns.
    cord=mat("Escapement tab cord",(.43,.33,.16),.14)
    for y,start in [(6.55,0),(.85,-pi/2)]:
        radius=.45
        wheel=pulley if start==0 else fixed_joint("SerenaEscapeGuide",(18.3,.85,8.66))
        for dz,r in [(-.07,.52),(0,.45),(.07,.52)]:
            mounted(shaft("Escape cord sheave",(18.3,y,8.66+dz),r,.08,alloy,'Z'),wheel)
        for i in range(10):
            a=start+i*pi/20
            b=a+pi/20
            beam("Escapement cord wrap",(18.3+radius*cos(a),y+radius*sin(a),8.66),(18.3+radius*cos(b),y+radius*sin(b),8.66),.08,.08,cord,anchor)
    beam("Cord to guide",(16.65,7,8.66),(18.3,7,8.66),.08,.08,cord,anchor)
    beam("Cord to tension pulley",(18.75,6.55,8.66),(18.75,.85,8.66),.08,.08,cord,anchor)
    run=fixed_joint("SerenaEscapeRun",(18.3,.4,8.66))
    mounted(shaft("Escapement cord to carrier",(9.15,.4,8.66),.045,18.3,cord),run)
    mounted(box("Escapement cord clamp",(0,.4,8.66),(.26,.26,.28),alloy),carrier)
    run.scale.x=23.3/18.3
build_escapement()
