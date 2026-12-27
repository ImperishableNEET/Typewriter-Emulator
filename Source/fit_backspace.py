"""Fit a provisional Backspace linkage under the continuous keyboard surround.
Run once on Godiva - Keyboard panel.blend. Positions are model clearance estimates.
"""
import bpy
from pathlib import Path
import sys
scene = bpy.context.scene
scene.frame_set(1)

def get(name):
    return scene.objects['Backspace | ' + name]

shaft = get('input rockshaft')
shaft.location.z = .64
# Connect to the lower end of the stem, below the cap skirt.
get('key stem clevis').location.z = -.245
get('front crank pin').location = (0, -.035, -.018)
get('rockshaft input arm').data.splines[0].points[-1].co = (0, -.035, -.018, 1)
for vertex in get('input crank').data.vertices:
    vertex.co.z *= .48
arm = get('rockshaft output arm')
eye = get('pull rod forward eye')
eye.location = (1.08, .2, .131)
points = arm.data.splines[0].points
for index, point in enumerate(points):
    t = index / (len(points) - 1)
    point.co = (eye.location.x, eye.location.y*t, eye.location.z*t, 1)
bpy.context.view_layer.update()
output = Path(sys.argv[sys.argv.index('--output') + 1]).resolve()
bpy.ops.wm.save_as_mainfile(filepath=str(output), compress=True, relative_remap=False)
