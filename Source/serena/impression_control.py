"""Carrier impression regulator. IBM service manual PDF p. 157, figure 4;
operating instructions PDF p. 10. Link dimensions and angles are estimates.
The detent comb opens to the operator's right. Five is nearest the operator.
"""
from math import radians, tan


def build_impression_regulator():
    group("Impression regulator and print cam")
    x, y, z = 2.04, 4.50, 10.79
    # Clear the right side of the earlier solid proxy at the linkage. The
    # rail under the carrier and both ends of the casting remain intact.
    casting = bpy.data.objects["Carrier casting"]
    bpy.context.view_layer.update()
    recess = carrier.matrix_world @ Vector((3.39, 3.84, 10.08))
    cut(casting, "Print mechanism opening", recess, (4.45, 2.42, 2.34))
    lever = joint("SerenaImpressionLever", (x, y, z), rocker)
    beam("Right rocker cheek", (1.24, 4.55, 10.40), (x, y, z), .24, .23, alloy, rocker)
    height = 3.48
    grip_center = (x, y, z + height)
    mounted(shaft("Impression regulator pivot", (x, y, z), .13, .46, steel), rocker)
    beam("Impression lever stem", (x, y, z - .37), grip_center, .10, .14, steel, lever)
    mounted(shaft("Impression follower eccentric", (x, y, z - .37), .13, .34, alloy), lever)
    grip = joint("SerenaImpressionGrip", grip_center, lever)
    mounted(box("Impression control finger knob", grip_center, (.32, .33, .46), keys, .13), grip)
    # IBM service PDF pp. 156-157, figures 3-4: print cam on the keyed
    # sleeve, roller below its working surface, fork engaging the lever pin.
    cam_center = (x + .18, 3.17, 10.62)
    cam = joint("SerenaImpressionPrintCam", cam_center)
    shaft("Print shaft", (0, cam_center[1], cam_center[2]), .14, 40.0, steel)
    mounted(shaft("Print sleeve", cam_center, .24, .96, steel), cam)
    cam_outline = []
    timing = json.loads((asset_dir / "selection.json").read_text(encoding="utf-8"))["timing"]
    for index in range(144):
        phase = index / 144
        angle = -pi / 2 - 2 * pi * phase
        rise = (phase - timing["rocker_start"]) / (timing["contact"] - timing["rocker_start"])
        fall = (timing["rocker_end"] - phase) / (timing["rocker_end"] - timing["contact"])
        u = max(0.0, min(1.0, rise, fall))
        radius = .44 + .23 * u * u * (3 - 2 * u)
        cam_outline.append((cam_center[1] + radius*cos(angle), cam_center[2] + radius*sin(angle)))
    mounted(section("Print cam working profile", x + .04, x + .33, cam_outline, steel, .013), cam)
    follower_pivot = (x + .19, 4.15, 10.05)
    follower = joint("SerenaImpressionFollower", follower_pivot)
    tip = (x + .19, 3.17, 10.02)
    mounted(shaft("Follower fulcrum", follower_pivot, .13, .48, steel), carrier)
    beam("Print cam follower", tip, follower_pivot, .16, .20, alloy, follower)
    mounted(shaft("Print cam follower roller", tip, .16, .24, steel), follower)
    for offset in (-.10, .10):
        beam("Slotted follower finger", follower_pivot, (x + .19, y + .11, z - .37 + offset),
             .14, .09, steel, follower)
    plate_z = z + 2.72
    step = 2.72 * tan(radians(6))
    span = 5 * step
    mounted(box("Impression scale", (x - .31, y, plate_z), (.41, span, .09), alloy, .035), carrier)
    mounted(box("Impression slot outer rail", (x + .35, y, plate_z), (.09, span, .09), alloy, .022), carrier)
    for index in range(6):
        tooth_y = y + (2.5 - index) * step
        width = .91 if index in (0, 5) else .35
        tooth_x = x - .06 if index in (0, 5) else x
        mounted(box("Impression plate detent", (tooth_x, tooth_y, plate_z), (width, .10, .09), alloy, .023), carrier)
    for setting in range(1, 6):
        number_y = y - (setting - 3) * step
        mounted(legend(str(setting), (x - .31, number_y, plate_z + .055), .24, keys), carrier)

build_impression_regulator()
