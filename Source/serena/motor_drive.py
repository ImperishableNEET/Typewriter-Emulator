"""IBM Selectric service manual PDF pp. 11–12, figures 1–4.

Shaded-pole drive. The external motor end, clutch sections and right-hand
drive coupling are reconstructed to the existing chassis envelope.
"""
def build_motor_drive():
    group("Motor clutch and operational drive")
    y, z = 10.9, 6.8
    pulley = bpy.data.objects["SerenaMotorPulley"]
    rotor = joint("SerenaMotorClutchHub", (8.58,y,z), motor)
    mounted(shaft("Motor rotor shaft",(8.95,y,z),.23,1.68,steel),rotor)
    mounted(shaft("Hub plate boss",(8.42,y,z),.63,.36,alloy),rotor)
    plate = [(-.98,-.82),(-.71,-1.04),(.54,-.78),(.94,.59),
             (.95,.83),(.72,1.01),(-.55,.79),(-.97,-.52)]
    def outline(points, sign=1):
        return [(y+sign*u,z+sign*v) for u,v in points]

    mounted(section("Motor clutch pivot plate",8.46,8.61,outline(plate),alloy,.035),rotor)
    mounted(shaft("Motor pulley plastic bushing",(9.04,y,z),.32,.79,ivory),pulley)
    # The two opposed pawls share a toothed pulley nose. At speed the
    # weighted ends swing outward and their short inward noses approach it.
    teeth = []
    for i in range(5):
        for phase,radius in ((-.12,.41),(-.03,.52),(.12,.52),(.76,.41)):
            a=(i+phase)*2*pi/5+radians(23.6)
            teeth.append((radius*cos(a),radius*sin(a)))
    mounted(section("SerenaMotorClutchRatchet",8.68,9.05,outline(teeth),steel,.012),pulley)
    pivot_uv = (.62,.76)
    # Both masses project above their pivots. The little nose below each
    # pivot approaches the center as the upper mass swings outward.
    weight = [(.47,.81),(.54,1.23),(.77,1.47),(1.00,1.43),(1.18,1.17),
              (1.28,.75),(1.25,.28),(1.12,-.19),(.97,-.44),(.76,-.43),
              (.65,-.23),(.68,-.14),(.89,-.10),(.90,.24),(.74,.46),(.52,.58)]
    pin_material = mat("Motor clutch pivot oxide",(.12,.105,.08),.72,.30)
    for sign,label in ((1,"A"),(-1,"B")):
        py,pz = pivot_uv
        pawl = joint("SerenaMotorClutchPawl"+label,(8.78,y+sign*py,z+sign*pz),rotor)
        mounted(section("Weighted motor pawl "+label,8.67,8.89,outline(weight,sign),alloy,.035),pawl)
        mounted(shaft("Motor pawl pivot rivet "+label,(8.79,y+sign*py,z+sign*pz),.125,.46,steel),rotor)
        mounted(shaft("Motor pawl rest lug "+label,(8.72,y+sign*.83,z+sign*.14),.09,.25,pin_material),rotor)
        mounted(section("Hub spring anchoring ear "+label,8.49,8.62,
                outline([(.84,-.39),(.86,-.66),(.65,-1.33),(.48,-1.32),
                         (.48,-1.20),(.63,-.71),(.67,-.47)],sign),alloy,.022),rotor)
        mounted(shaft("Hub spring post "+label,(8.76,y+sign*.55,z-sign*1.26),
                      .064,.53,steel),rotor)
        mounted(shaft("Pawl spring post "+label,(8.94,y+sign*.69,z+sign*1.26),
                      .064,.23,steel),pawl)

    # The return springs react against the hub. Keep each fixed eye on its
    # post and extend the spring to the moving weight throughout engagement.
    def operated(uv,sign):
        u,v=uv
        py,pz=pivot_uv
        a=radians(-12)
        return Vector((8.99,y+sign*(py+(u-py)*cos(a)-(v-pz)*sin(a)),
                       z+sign*(pz+(u-py)*sin(a)+(v-pz)*cos(a))))

    for sign,label in ((1,"A"),(-1,"B")):
        end=Vector((8.99,y+sign*.69,z+sign*1.26))
        start=Vector((8.99,y-sign*.55,z+sign*1.26))
        end_delta=operated((.69,1.26),sign)-end
        verts=[]
        faces=[]
        fractions=[]
        turns=12
        count=turns*10+1
        for i in range(count):
            t=i/(count-1)
            a=t*turns*2*pi
            c=start.lerp(end,t)
            # Straight terminal portions seat directly on the eye posts.
            fade=min(1,t*12,(1-t)*12)
            for j in range(6):
                b=j*2*pi/6
                radius=fade*.069+.019*cos(b)
                verts.append((c.x+radius*cos(a),c.y+.019*sin(b),c.z+radius*sin(a)))
                fractions.append(t)
        for i in range(count-1):
            for j in range(6):
                k=(j+1)%6
                faces.append((i*6+j,i*6+k,(i+1)*6+k,(i+1)*6+j))
        spring=mesh("SerenaMotorClutchSpring"+label,verts,faces,steel)
        spring.shape_key_add(name="Rest")
        extended=spring.shape_key_add(name="Extended")
        for point,t in zip(extended.data,fractions):
            point.co+=end_delta*t
        mounted(spring,rotor)

    # Separate journal support from the rotating drive. Fig. 4, level 2
    # coupling: two hub extensions enter the torque limiter across the bearing.
    oy,oz=3.5,7.8
    operational=joint("SerenaOperationalShaft",(11.19,oy,oz),clutch_pulley)
    spindle=bpy.data.objects["Operational shaft"]
    spindle.parent=operational
    spindle.location=origins[spindle]-origins[operational]
    bronze=mat("Operational shaft bearing bronze",(.41,.235,.08),.74,.30)
    bearing=fixed_joint("SerenaOperationalBearing",(10.32,oy,oz))
    def annulus(name,x,length,inside,outside,material,parent):
        verts=[]
        faces=[]
        for i in range(60):
            a=2*pi*i/60
            for dx,r in ((-length/2,inside),(-length/2,outside),(length/2,outside),(length/2,inside)):
                verts.append((x+dx,oy+r*cos(a),oz+r*sin(a)))
        for i in range(60):
            n=(i+1)%60
            for j in range(4):
                k=(j+1)%4
                faces.append((i*4+j,i*4+k,n*4+k,n*4+j))
        mounted(mesh(name,verts,faces,material,.015),parent)
    mounted(shaft("Cycle pulley journal",(10.07,oy,oz),.46,1.02,alloy),clutch_pulley)
    annulus("Operational bronze journal bearing",10.27,.45,.47,.60,bronze,bearing)
    annulus("Power frame bearing boss",10.23,.25,.60,.78,alloy,bearing)
    beam("Power frame bearing support",(10.23,oy,oz-.65),(10.23,oy-.30,oz-2.3),.26,.54,alloy,bearing)
    for sign in (-1,1):
        mounted(box("Pulley hub drive extension",(10.73,oy+sign*.36,oz),(.64,.20,.23),steel,.025),clutch_pulley)
    annulus("Torque limiter coupling flange",11.08,.30,.32,.68,alloy,operational)
    mounted(shaft("Torque limiter spring seat",(11.31,oy,oz),.47,.22,steel),operational)

build_motor_drive()
