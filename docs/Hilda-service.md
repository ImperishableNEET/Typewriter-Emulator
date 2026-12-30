# Hilda • Olympia SM9 De Luxe

Choose Hilda, then **Machine → Escapement study**. This opens a second, isolated machine. Close with Escape or Back to desk. The draft, loaded paper, ribbon and service settings on the writing desk stay separate.

## Read the sheet

On any writing desk, point at the line you want to read and scroll. The wheel follows the pointer from the first step and allows 8× more magnification than the original close limit. Middle-drag to pan. Double-click the right mouse button to reset the view. The zoomed paper is shaded to cut glare without altering the ink raster.

## Follow one keystroke

1. In **Assembled**, pick any printing key. Drag Stroke to 46% to reach the ribbon. Compare black, red and stencil. Shift moves the segment. Choose Spacebar to see feed without a ribbon lift.
2. **Key linkage** shows the selected action in amber. The lower cover and paper are deliberately hidden here. Follow the wires and compare the separate spacebar lever.
3. In **Starwheel**, follow the selected catch. At normal settings the carriage holds until contact, moves half a pitch at about 57%, waits through 72%, then finishes one pitch by 84%. Oblique separates the wheel and rack in depth. Pinion side shows the fixed shoulder screw.
4. Compare **Pile** and **Skip**. The graph shows modeled carriage travel against stroke time. Drag the cursor with the Stroke slider. A pile holds the same column. A skip misses the first available locking tooth and travels two pitches. Choose Normal to reset all seven controls and replay.

Try setting return delay to 14% with normal lift. Lower relative pull to 65%, then raise it to 150%. The faster carriage can pass the first tooth before the holding face gets back. These are experiments in the model, not service adjustments for a real Olympia.

## Inspect tooth clearance

Choose **Rocker** and **Skip**, then turn on **Inspect tooth clearance** to pause. Set Stroke to 80% with the slider or arrow keys. Both pallets should clear tooth 01. Compare **Normal** at 32.2%, when the loose dog bears against a tooth. The force calculation reports a lock independently of the geometry check.

Each row shows the closest tooth to that pallet and a signed face margin in thousandths of one rack pitch. Red means the pallet surface enters the modeled tooth, amber means the result is near the numerical resolution, and positive values indicate separation. At a corner the margin measures a simultaneous offset of the tooth faces. It is unsuitable for setting a real machine's clearance.

## What the evidence supports

Owner views 09–11 establish the cream printing keys, green shifts and clear/set controls flanking the spacebar. Views 15–18 document the underside. The underside frame stamp in 15 and 18 appears to read 3028010. Its status as the machine serial remains unconfirmed. The other Olympia's serial belongs to Helga.

The 1971 Olympia SM8/9 and SKM parts catalog, volume 2, printed page 1 limits SM coverage to machines after 3,878,902. Use pages 6 and 22–23 for comparison of spacebar, lever and segment assemblies. Pages 18–19 identify the SM starwheel (4), shoulder screw (5), release lever (6), silencer spring (11), loose dog (26), compression spring (27), rocker (28) and spring (29). Page 20 covers the electric SKM. The [SM9-only Ames catalog, printed pages 14–15](https://site.xavier.edu/polt/typewriters/OlympiaSM9parts.pdf#page=15) also shows rocker 06/1115-000.2, loose dog 06/1367-000.2/02 and bearing screw 06/1823-001.1/10. The shared parts support the assembly layout. The spacing, spring seats and travel are fitted to the simulated wheel.

Choose **Rocker** from the study camera menu. The fixed receiving pallet moves with the bridge. The holding dog pivots on the bridge as the wheel clears, then returns against the next tooth. Spring 29 follows its stud and spring 27 shortens between the lower tongue and its seat. The study reports the modeled spring loads and the active stop. Watch **Receiving lock** at 62%, **Free** near 75%, then **Holding lock** at 90%. Only the face carrying the carriage load is highlighted.

## Spring return and backlash

Set **Trip play** to 9% at full lift. The remaining 91% falls short of the modeled 92% breakover and the carriage piles. Reduce play to 7% to restore release. During a return or backspace on the writing desk the rack crosses an assumed 0.025 pitch of clearance before driving the pinion. The spring takes up this clearance again at the stop.

**Spring rates** scales both 27 and 29. Compare 75% and 125% at 73% stroke. The softer rocker still holds the wheel on the receiving face while the stiffer one has released it. The return uses preloaded linear springs and equivalent rotational inertia. The dog resets unloaded and stretches spring 29 on the final advance. A returning dog that misses a tooth must wait for the next gap. A very late catch can still be in progress at the end of the study.

The report gives relative loads. Compression uses a rocker coordinate, while spring 29 and stop reaction use equivalent rack forces. A free wheel has zero stop reaction. A seated stop takes the carriage pull. Impact views add a brief dynamic load to the static seat reaction. The spring-rate and initial-tension assumptions follow the modeling approach in Shigley, 10th ed., §§4–1 and 10–11. Olympia supplies the assembly layout only.

The owner confirmed that the return handpiece is bright metal throughout. Its folded face shares the arm finish. The sheet now wraps to the bail and rises above the margin jaws. The clearance check samples letter paper and postcards across six feed settings and eleven bail positions. It does not cover every hand deformation.

## Tooth contact

Choose **Rocker** and **Normal**. Switch **Full stroke** to **Receiver impact** or **Holding impact**. Play or drag **Impact** to step through the first 0.7% of a stroke after that catch. The percentage beside the slider is the fraction of this short window. The report gives the corresponding time in the whole stroke. A missing catch falls back to full travel.

The highlighted tooth is amber under load and blue during separation. The trace shows the sum of tooth and pallet deflection above the centre line and the gap below it. Each graph scales to its own peak. Compare the numerical values in thousandths of a pitch. The study starts at column 30. Tooth 01 normally lands on both faces. Change **Tooth 01 rate** and compare with **Skip**, where the holding dog catches tooth 02 instead. Presets restore the nominal rates.

The teeth are numbered in the modeled wheel's local frame. Fitting the nose positions against its leading flanks reduced the seated gaps found in the original mesh. The wheel and pallet use two equivalent elastic springs in series. The approaching speed comes from the carriage drive at the first crossing of the seat. The local mode uses reduced carriage and reflected drum mass. Viscous loss acts during compression only. Elastic recovery produces the separation speed, then the drive closes the gap. Successive smaller impacts settle below a millionth of a pitch or after six contacts. The local motion acts on the wheel and pallet while the rack retains its indexed position.

Johnson, *Contact Mechanics*, chapter 11, especially p. 362, equations 11.40–41, gives the loading and recovery energy comparison. The modeled tooth is a flat-sided wedge. The linear stiffness and damping are illustrative assumptions, with no measured radii to justify a spherical Hertz fit. This is a reduced impact model with pre-fitted contact windows. It does not calculate stress, plastic damage or wear.

## Metal type faces

The 44 slugs carry two raised faces each. As on Serena, the raised outlines come from the optical print samples. The faces are mirror images when viewed from the platen. Hilda's 52-row cells are uniformly scaled to the modeled segment shift. The nominal contour follows 30% opacity. The faint W and M use 7.5% and 16% to retain their strokes. The result reproduces the specimen shapes, including irregularities in the impressions. It is not a measurement of an unworn casting. The printed pages still use the original atlas.

## Carriage drive and paper

Hilda starts with the rear rest upright and fully extended. Click the bail rod to swing it, click again to reverse, or drag to set the angle. The two roller positions remain independent.

In the study, compare 75% and 125% carriage mass around 55% stroke. With the same spring setting the lighter carriage arrives first. Relative pull sets mid-rail preload. The calculated pull includes the winding at the current column.

Olympia SM9 rear frame plates 14–16 identify guide 18, drawband 19 and spring drum assembly 20. The later SM8/9 catalog shows the separate tab brake including cork insert 46 and drum 48. This supports the component distinction. Hilda predates the later catalog’s serial range.

The model uses a taut band at constant radius. Return pays out the band and winds the spring. As the carriage advances, spring pull falls linearly with payout lost (Shigley, 10th ed., §4–1). Effective moving mass includes drum inertia divided by radius squared (Newtonian dynamics, Norton, Design of Machinery, 2nd ed., ch. 11). Each free run starts at rest. Tab adds equivalent viscous damping until the selected stop. This approximates the brake and omits actual cork friction and gear engagement.

## Model limits

The existing 20-tooth geometry, pitch, half-step handoff, travel timing and 95% trip threshold are assumptions. The study uses normalized spring force and inertia, indexed carriage stops with local elastic motion and repeated tooth windows. The one-way locks use pitch coordinates. Mesh clearance checks are separate from the force calculation. Return delay moves the locking window. Preload, rate, drag, mass, inertia and damping are unmeasured. Stroke time is normalized for printing and spacing. Normal typing shares the default travel law. Faults stay on the study bench. The model does not measure spring rate, tooth stress, wear, restitution or real repair clearances.

## Physical integrity checkpoint · Hilda and Serena local build

Rebuild Hilda's metal relief with python Source/hilda/relief.py from the repository root, then reimport in Godot. The ink atlas stays separate. Candidate thresholds recover connected strokes from weaker ink, preserve intentional dots and separators, and favor the expected number of enclosed counters on selected characters. Small holes and diagonal-only joints are repaired. These are inferred outlines at scan resolution. The photographed impression cannot establish the actual die edge or relief height.

Baseline/Hilda/sorts.gd checks all 88 face placements, the depth of each backing and blade, and the 44 moving slug envelopes against their neighbors at 33 samples per stroke. The sampled minimum separating-axis gap was about 0.14 mm at model scale. The calculation uses the nominal box dimensions from build_hilda.py in the die frame. Shift moves the bank together. It cannot certify unsampled motion, linkage clearances elsewhere or the real Olympia.

Reviewed assembled return at 0, 12 and 26 columns of pull, assembled and linkage views of shifted H at rest, during travel and at strike, a second close view of the basket, and isolated dog catches. No obvious case breach in those views. Sheet curvature around the extended center rest remains estimated. A close camera aimed into the covered basket can be fully occluded. Use the linkage view and aim along the face normal.
