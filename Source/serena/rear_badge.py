"""Rear nameplate on Serena's removable blue centre cover.

Owner photo 1000162730 places a pale, square jewel about a fifth of the
way across the case as seen from behind. A photographed beige Correcting
Selectric II resolves the striped IBM, Correcting, and Selectric II lines:
https://i.ebayimg.com/images/g/qLMAAOSwtHxm9aZi/s-l1600.jpg
IBM Adjustment Parts Manual, printed p. 68, illustrates the centre cover
but does not resolve the artwork. Badge dimensions and position are estimates.
"""


def build_rear_badge():
    # Share the printed mesh and UVs with the bonnet jewel. From behind,
    # the reader's right is -X and the top of the lettering faces the platen.
    face = bpy.data.objects["Maker plate rim"].data
    badge = bpy.data.objects.new("Rear IBM Correcting Selectric II jewel", face)
    rear.users_collection[0].objects.link(badge)
    badge.parent = rear
    width = 2.55
    badge.scale = (width / 1.87, width / 1.83, 1.0)
    run = rear_shoulder[0] - rear_crest[0]
    fall = rear_crest[1] - rear_shoulder[1]
    slope = atan2(fall, run)
    badge.rotation_euler = (slope, 0, pi)
    y = rear_crest[0] + .45 * run
    z = rear_crest[1] - .45 * fall
    badge.location = (14.1, y + .026 * sin(slope), z + .026 * cos(slope))


build_rear_badge()
