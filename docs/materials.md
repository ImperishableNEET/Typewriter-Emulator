# Godiva wheel material study

Machine → Escapement. Choose the incoming tooth, yield and assumed sliding fraction.
Apply 1 or Apply 10,000 repeats that tooth's cycle. Reset wheel before comparing
materials. Damage stays in the study during this session. Play and ordinary typing
do not accumulate it. Hover over the results for pressure and area.

## Geometry audit

Run python Handoff/contact_section.py with NumPy. The script sections the exported
triangles halfway through each axial overlap at the reference tooth BVH thresholds.
Undoing the wheel angle places both contacts on tooth +1 relative to the starting
wheel index. Fixed and movable dogs have separate axial tracks on that tooth.
The selection names the incoming tooth. The marker follows it throughout.

| Measured on the reconstruction | Fixed | Movable |
|---|---:|---:|
| Axial overlap, mm | 0.600 | 0.970 |
| Moment arm of dog normal, mm | 1.423 | 4.107 |
| Normal travel per rack mm | 0.19863 | 0.57351 |
| Span at 50 µm normal offset, mm | 0.2507 | 0.2083 |

These are model measurements. The relief facets are modeled bevels. Their
machining radius, roughness, hardness and actual engagement remain unknown.
Johnson, Contact Mechanics p.109 discusses edge sensitivity. Shigley, Mechanical
Engineering Design 10th ed. §3-19 treats curved bodies. A smooth Hertz radius
cannot be established here. Bhushan ed., Modern Tribology Handbook vol.1
p.131 distinguishes relative sliding from surface motion.

## Reduced model and limits

### Impact audit

Hermes 3000 & Media 3 Repair Bible, HP-2/66 pp. 60–62, 71. The 1966
drawings postdate the 1962 machine. They support the 0.4 mm first step
(0.3–0.5) and 0.2 mm fixed-dog axial gap (mesh 0.199997 mm). The 0.6 mm
loose-dog adjustment is a separate clearance, unrelated to fixed-dog overlap.
The fitted 5.2 N pull and 0.65 N resistance imply 597 gf pulling right
(max 800) and 464 gf restraining left travel (min 400). These slow checks
do not establish impact stiffness, effective mass or damping.

Johnson, Contact Mechanics p.352 motivates checking incident kinetic energy
against work. No spherical Hertz law was used. At tooth 1, default settings:

| Model quantity | Fixed | Movable |
|---|---:|---:|
| Incident energy, mJ | 1.835 | 9.556 |
| Rack reaction peak at first touch, N | 475 | 1084 |
| Elastic rack reaction at maximum closure, N | 183 | 415 |
| Corresponding normal force, N | 921 | 723 |
| Projected patch, mm² | 0.00393 | 0.08709 |
| Area needed at assumed hardness, mm² | 0.307 | 0.241 |
| Elastic trial mean pressure, GPa | 234.6 | 8.31 |

The old 462 and 21 GPa combined the dashpot maximum at zero penetration
with a later contact area. That ratio cannot represent a simultaneous load
and footprint. Face now compares kx at maximum closure with a section at
that wheel angle. The transient total rack peak remains available separately
and still drives the conservative root trial. During scrubbing x is the
largest closure so far. Hover for details.

The normal force follows virtual work with a stationary frictionless catch.
The short fixed moment arm multiplies rack force by 5.03. Its contact is
near the crest on a shallow dog surface, about 6.3 degrees between sliding
direction and dog tangent. Pressure is particularly sensitive to that angle.
For small closure the projected width grows nearly linearly with travel.
Consequently reducing pull alone shrinks both elastic force and patch and
barely changes their ratio. The 40,000 N/mm whole-train stiffness, imposed
motion, unresolved edge relief and rigid footprint dominate this result.

The audit rotates all 18 exported teeth through 19 offsets per catch. It
checks both moment arms by finite differences and reproduces the mean
widths in ToothMaterial. The midpoint span is corrected for the modeled edge relief using
512 axial slices of one reference tooth (256-slice cross-check). Width variation between modeled teeth stays below 0.3 µm.
The separate normal-offset table above is still used for wear. No pressure
is extrapolated past 200 µm rack closure.

Both trial pressures exceed assumed hardness. Do not use these values as
physical pressures or life predictions. Obtain close profile views normal
to the arbor with scale, witness marks at both dogs, and dynamic carriage
speed and rebound before changing flank angle or stiffness. Neither the
service drawing nor a rendered bevel establishes a local contact radius.

### Profile stiffness comparison

Enable Profile stiffness under Machine → Escapement. Reset the specimen
before comparing accumulated wear. The standard live drive retains the
fitted whole-train rate. The checkbox compares local contact alone and
does not add the fitted rate in series, which could count contact twice.

Johnson, Contact Mechanics p.64 equations 3.56–57 gives the flat elliptical
punch displacement. Replace the projected strip by an equal-area ellipse
with the same aspect ratio. For semiaxes a,b the normal incremental rate
is 2 E* AGM(a,b), with reciprocal reduced modulus equal to the sum of the
two elastic compliances (1−ν²)/E. Both surfaces assume 200 GPa, ν=0.30.
Shigley 10th ed. p.163 equation 4–1 defines incremental stiffness in the
force direction. Multiply by the squared normal projection into rack
coordinates, then integrate over closure. Damping uses the previous 0.62
ratio with secant stiffness. The first fractional time step samples the
reaction at midstep. The displayed number is F/x at peak closure so far.

At 5.2 N, fixed and movable rates are 0.855 and 14.47 kN/mm. The 37.0 and
18.9 µm closures imply elastic trial means of 5.16 and 4.38 GPa. Both
exceed assumed hardness. The patch shape, elastic half-space approximation,
constant initial moment arms and absence of support compliance limit this
comparison. These values do not identify the real machine's stiffness.

The [1966 service drawing](https://machineaecrire.ch/wp-content/uploads/2021/11/reglages_3000_66.pdf)
and Repair Bible pp.62,91 show adjustment landmarks. The
[Typerius close-ups](https://typeri.us/posts/hermes-carriage-release)
show the release linkage. Neither establishes working facet angles or
radii for the 1962 wheel. Retain the mesh pending direct measurements.
At shallow closure only about 76% and 90% of nominal axial overlap
contribute to the projected patch. The previous full-width estimates
understated the pressure even with the baseline spring.

Run Handoff/profile_checks.gd for the circular punch limit, monotonicity,
inverse load mapping, integration refinement and split frames on all teeth.

### Wear and root response

- Archard volume uses K = 0.0001 times normal load integrated over estimated
  loaded sliding distance divided by hardness. Project rack motion onto the
  tangent using the 13 mm tip radius and normal ratio. The slip slider scales
  this motion (default 10%). Zero gives no wear. Divide volume by the respective
  50 µm envelope area for a track-average scenario. Williams, Engineering
  Tribology pp.167–169 discusses regime and coefficient variability. No
  machine-specific coefficient or lubrication state was inferred.
- Root trial bending retains the tangential cantilever approximation (2.7 mm
  arm, 2 mm width, 2.9 mm root, E = 200 GPa). Flank loss no longer thins the
  entire root. Integrate rectangular elastic-perfectly plastic residual curvature
  analytically after unloading. Keep maximum same-direction bend across both
  impacts. No axial or notch stress, fatigue or strain hardening is solved.
- Each track delays its own catch through normal projection. Root set affects
  both. The display shows worst track wear and shared bend. Repeated blocks
  freeze loads until the next application. Reject the whole block at the
  plastic hinge or beyond 50 µm combined loss. Face overload still allows
  explicitly experimental comparisons.
