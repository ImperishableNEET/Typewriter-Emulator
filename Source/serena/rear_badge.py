"""Thin insulation plate on the rear shell, from owner photos 1000187390/92."""
# Shape the already split casting so the original narrow bonnet and service
# clearances survive the rear profile change. Blend into the untouched controls.
rear_crest = (18.72, 15.56)
rear_shoulder = (18.15, 3.44)
for v in rear.data.vertices:
    x,y,z = v.co
    # Open the existing cast fillet at each deck shoulder without moving
    # the keyboard apertures or the moving bonnet directly above it.
    if abs(x) > 19 and -5.8 < y < -3.9 and 7.4 < z < 9.4:
        fillet = max(0,1-abs(y+4.14)/1.66)*max(0,1-abs(z-7.9)/1.5)
        v.co.y -= .36*fillet
        v.co.z += .21*fillet
    if y > 15.92:
        weight = min(1, (y-15.92)/.88)
        if z > 12.2:
            fraction = min(1,(z-12.2)/3.94)
            delta_y = -.15 + 2.02*fraction
        else:
            fraction = max(0,(z-2.1)/10.1)
            delta_y = -.35 + .20*fraction
        v.co.y += weight*delta_y
        v.co.z -= weight*.58*max(0,min(1,(z-12.2)/3.94))
        # The original shoulder bevel used two planes. Align their exterior
        # vertices to the single shallow rear face visible in the new view.
        if 10.8 < z < 13.5 and y > 18.15:
            original_y = (18.7-(z-12.2)*1.85/3.94 if z>12.2
                          else 18.5+(z-2.1)*.2/10.1)
            if y-original_y > -.15:
                v.co.y = 18.15+(v.co.z-3.44)*.57/12.12 - .19*(abs(x)/24.64)**6
    # Raise the rear seam into the photographed pan, keeping the apron low.
    if z < 4:
        v.co.z += 1.34*max(0,min(1,(y+18.62)/37.12))*max(0,(4-z)/1.9)
    if y < -15:
        v.co.z += .4*min(1,(-15-y)/4.2)*max(0,min(1,(z-2.1)/2.7))
rear.data.update()

def build_rear_badge():
    badge = make_jewel()
    badge.name = "Rear IBM double insulation plate"
    material = badge.data.materials[1]
    texture = next(n for n in material.node_tree.nodes if n.type == "TEX_IMAGE")
    texture.image = bpy.data.images.load(str(Path(__file__).with_name("rear-insulation-plate.png")))
    texture.image.pack()
    material.name = "Rear insulation plate printing"
    badge.parent = rear
    badge.scale = (2.25 / 1.87, 2.25 / 1.83, .38)
    run = rear_shoulder[0] - rear_crest[0]
    fall = rear_crest[1] - rear_shoulder[1]
    slope = atan2(fall, run)
    badge.rotation_euler = (slope, 0, pi)
    badge.location = (14.1, rear_crest[0] + .22*run + .025*sin(slope),
                      rear_crest[1] - .22*fall + .025*cos(slope))

build_rear_badge()
