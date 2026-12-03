"""Multiple-copy linkage, executed by build_serena.py before export.

IBM service manual Fig. 6 (PDF p.158) and print adjustment 1 (p.161).
Dimensions, eccentricity and detent angles are fitted estimates.
"""

def build_copy_control():
    group("Multiple copy control")
    # Replace the static placeholder in the inner left selector slot.
    bpy.data.objects.remove(bpy.data.objects["Selector lever"], do_unlink=True)
    lever = fixed_joint("SerenaCopyControlLever", (-21.6, 14.5, 12.65))
    mounted(shaft("Copy control cross shaft", (0, 14.5, 12.65), .15, 43.8, steel), lever)
    beam("Copy control stamped lever", (-21.6, 14.5, 12.65),
         (-21.6, 13.57, 16.3), .22, .26, steel, lever)
    grip = box("SerenaCopyGrip", (-21.6, 13.57, 16.30), (.38, .41, .82), keys)
    grip.rotation_euler.x = .25
    mounted(grip, lever)
    mounted(shaft("Copy lever detent button", (-21.37, 14.05, 14.42),
                  .13, .28, steel), lever)
    # Spring steel sector, scalloped along the lower edge at five positions.
    center_y, center_z = 14.5, 12.65
    def point(angle, radius):
        return (center_y + radius * sin(angle), center_z + radius * cos(angle))

    lower = []
    for step in range(5):
        angle = radians(-14 + 7 * step)
        for offset, radius in ((-3.5, 1.91), (0, 1.96), (3.5, 1.91)):
            if lower and offset == -3.5:
                continue
            lower.append(point(angle + radians(offset), radius))
    outline = lower + [point(radians(angle), 2.06) for angle in (17.5, 7, 0, -7, -17.5)]
    section("Copy lever spring detent", -21.32, -21.23, outline, steel, .01)
    box("Copy detent spring mounting ear", (-21.25, 15.25, 14.49), (.16, .35, .22), alloy)

    carriage = fixed_joint("SerenaCopyCarriage", (0, 0, 0))
    for side in (-1, 1):
        x = side * 20.13
        mounted(shaft("Copy control eccentric collar", (x, 14.5, 12.85),
                      .47, .34, steel), lever)
        # The eccentric runs between front and rear vertical adjusting faces.
        for direction in (-1, 1):
            y = 14.5 + direction * (.47 + .09)
            mounted(box("Platen eccentric adjusting face", (x, y, 12.8),
                        (.37, .18, 1.28), alloy, .025), carriage)
            mounted(shaft("Adjusting plate screw", (x+side*.22, y, 12.33),
                          .105, .10, steel), carriage)
        lo, hi = sorted((x-side*.20, x-side*.43))
        mounted(section("Carriage end plate", lo, hi,
                        [(7.38, 11.40), (7.4, 12.09), (9.0, 12.21),
                         (13.61, 13.22), (15.22, 13.25), (15.23, 12.0),
                         (13.78, 11.9), (9.16, 11.34)], alloy, .06), carriage)

    for name in ("SerenaPlatenFeed", "SerenaPaperBail", "SerenaFeedRollRelease",
                 "SerenaIndexRatchet", "SerenaIndexPawl", "SerenaPlatenLatchLeft",
                 "SerenaPlatenLatchRight"):
        attach(bpy.data.objects[name], carriage)
    for obj in list(bpy.data.objects):
        if obj.name.startswith("Platen bearing carrier"):
            attach(obj, carriage)
        elif obj.name in ("Paper guide and rear scale", "Paper guide graduations") or (
                obj.type == 'FONT' and obj.parent is None and abs(obj.location.y - 11.532) < .001):
            attach(obj, shell)


build_copy_control()
