"""Profile of Serena's molded handwheel, estimated from owner photo 1000162732."""

from math import cos, sin, tau


def platen_knob(mesh, side, material):
    # Axial offset, radius and flute depth in cm, from the hub to the outer lip
    # and back down into the pocket occupied by the separate knob-end inset.
    profile = [
        (-.76, .65, 0), (-.70, .73, 0), (-.10, .75, 0),
        (-.06, .83, 0), (-.04, 2.14, 0), (.00, 2.25, .012),
        (.08, 2.33, .040), (.17, 2.37, .058), (.89, 2.37, .058),
        (.98, 2.35, .042), (1.035, 2.30, .017), (1.055, 2.245, 0),
        (1.052, 2.18, 0), (1.026, 2.135, 0), (.968, 2.11, 0),
        (.854, 2.075, 0), (.803, 2.025, 0), (.785, 1.975, 0),
        (.78, 1.91, 0),
    ]
    reeds = 72
    samples = reeds * 4
    vertices = []
    for axial, radius, flute_depth in profile:
        for i in range(samples):
            angle = tau * i / samples
            r = radius - flute_depth * (1 - cos(reeds * angle)) / 2
            vertices.append((side * axial, r * cos(angle), r * sin(angle)))

    faces = [tuple(reversed(range(samples)))]
    for j in range(len(profile) - 1):
        base = j * samples
        for i in range(samples):
            a = base + i
            b = base + (i + 1) % samples
            faces.append((a, b, b + samples, a + samples))
    faces.append(tuple(range(len(vertices) - samples, len(vertices))))
    knob = mesh("Reeded platen knob", vertices, faces, material)
    for polygon in knob.data.polygons:
        polygon.use_smooth = len(polygon.vertices) == 4
    knob.location = (side * 25, 8.7, 13.75)
    return knob
