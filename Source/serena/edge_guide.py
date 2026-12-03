# IBM Adjustment Parts Manual, printed p. 68, shows the 8XX center cover.
# IBM service manual, PDF pp. 170 and 233, shows a sliding guide clipped to
# the center cover behind the platen. The working face meets the left edge
# of the centered 11-inch virtual stock (operating instructions, pp. 4, 10).
group("Paper edge guide")
guide_face_x = -11 * 2.54 / 2
edge_guide = empty("SerenaPaperEdgeGuide", (guide_face_x, 11.75, 16.10))
attach(section("Paper edge guide clip", guide_face_x - .80, guide_face_x - .12,
               [(11.39, 15.35), (11.39, 16.16), (11.47, 16.28),
                (12.01, 16.28), (12.10, 16.17), (12.10, 15.50),
                (11.97, 15.50), (11.97, 16.10), (11.53, 16.10),
                (11.53, 15.35)], keys, .035), edge_guide)
attach(section("Paper edge guide upright", guide_face_x - .18, guide_face_x,
               [(10.81, 15.47), (10.83, 16.07), (11.36, 16.74),
                (11.64, 16.79), (11.98, 16.27), (11.96, 16.12),
                (11.51, 16.10), (11.44, 15.45)], keys, .045), edge_guide)
attach(edge_guide, shell)
