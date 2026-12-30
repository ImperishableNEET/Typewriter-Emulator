# Mechanical inspection and performance

Run the scripts from the project root with Godot 4.4.1. Use a fresh temporary APPDATA directory for each run and set HILDA_QA and SERENA_TEST_PROFILE to isolated. The benchmark types on the mounted sheet.

Use --path GodivaStudio --fixed-fps 60 --audio-driver Dummy --script ../Handoff/desk_benchmark.gd for the graphical run. The 1440 × 900 viewport uses 120 frames per phase. Frame times measure elapsed time between process frames. Dispatch measures synchronous desk calls and excludes keyboard hardware and display latency. The return phase contains one return per desk.

| Desk | Idle median ms | Typing median ms | Typing p95 ms | Letter dispatch median ms |
| --- | --- | --- | --- | --- |
| Godiva | 8.44 | 8.31 | 11.47 | 0.287 |
| Hilda | 8.38 | 8.32 | 11.31 | 0.227 |
| Serena | 8.38 | 8.43 | 9.65 | 0.125 |

Initial Windows OpenGL run on RTX 3090. For the isolated headless godiva_benchmark.gd run, set GODIVA_BENCH_PROFILE to the disposable APPDATA path and use --fixed-fps 60 --quit-after 1150. It measures 24 Returns and separates profile setup, sampling, indexing, normals and submission. Paired straight-sheet rebuild medians went from 32.38 to 20.10 ms for Letter and 8.38 to 4.60 ms for Postcard. Vertices, normals, UVs and indices matched across 80 poses including skew and lateral displacement. Host load affects timings.

## Hilda clearance study

Run --headless --path GodivaStudio --script ../Handoff/hilda_clearance.gd with the isolated profile above. Normal, Pile and Skip each use 1,001 regular samples, refinement near crossings and extra samples at modeled impacts. The test bounds residual loaded overlaps and rejects overlap beyond numerical resolution at an unrelated tooth or during free motion.

The inspector transforms deformed pallet triangles into wheel coordinates, rejects separated bounds and clips against six planes of each extruded tooth. It closes each tooth at its root chord and excludes the wheel core. The signed uniform face offset differs from a Euclidean gap. Resolution is one millionth of a scene unit. Sampling cannot certify continuous clearance or detect every form of solid containment.

On the local build based on d4b4c80, Skip at 80% showed the free loose dog entering tooth 01 by 0.000527 scene units. Changing rocker angle traded interference between pallets. Holding the fixed side at 0.9755 and moving the loose side from 0.9445 to 0.9453 in the generator cleared the crossing. The 0.0302 thickness is an inferred fit. Olympia SM9 parts pp. 14–15 and SM8/9 plates 18–19 support the layout. Owner views 15–18 do not resolve axial fit.

For graphical comparison run ../Handoff/inspect_contact.gd with SHOTS set to an existing directory. Starwheel, Rocker and Assembled views include first contact, peak and rebound for the extreme four-tooth skip. The Slow and Fast cases now run in the standard sweep.

### Four-tooth skip

Set delay to 24%, pull to 150%, mass to 75% and springs to 125%. At 92.265625% the earlier get_faces() path reported -0.00000695 in scene units. Replaying the original pose with the indexed render vertices instead gave +0.00002142. The reported penetration was a measurement artifact. The same replay exposed a real timing mismatch at the first impact at 91.6408%. The loose dog was still +0.001507 away while the model was already compressing it.

Using rigid link position analysis from Norton, Design of Machinery, §4.3, sweep the rocker at zero reset while retaining the wheel at the fourth stop. Fit the dog angle on its shoulder screw to the approaching flank. The fitted fraction 0.1208 - 0.1376 q + 0.097 q² covers rocker stroke q from 0 to 0.4 with a small positive fit margin. Fade out before neutral. These coefficients come from this mesh. They are not measured Olympia settings. Johnson, Contact Mechanics, p. 362, equations 11.40–41, informs the separate energy and recovery model. Spring rates, impact times and rebound energy are unchanged.

The independent fit check projects the deformed end ring into the wheel plane, then compares each pallet vertex against the edge in its radial sector. This avoids counting intersections against distant teeth. The standard test also samples the exact former failure time, impact, peak and recontact. It requires the correct fourth tooth and positive clearance within numerical resolution, with at most 0.000025 scene units at those loose-dog samples. Clearance under load remains a fit residual and should not be interpreted as a physical air gap.

Run ../Handoff/hilda_reading.gd and ../Handoff/reading_desks.gd with graphical rendering, a fresh disposable APPDATA per invocation, HILDA_QA=isolated, SERENA_TEST_PROFILE=isolated and SHOTS set to an existing directory. The tests type on each desk, check anchoring through magnification, reset the view and compare the document or impression history. Inspect read31.png, g27.png and s32.png for legibility.

The writing desks use the same wheel ratio and cursor anchor. Godiva shifts the orthographic center. Hilda and Serena shift the perspective frustum and use ReadingLens for picking. All three shade the display copy of the paper. The page raster, strike strength and exported ink remain independent of zoom.

Methods consulted include Ericson, Real-Time Collision Detection §§5.1.9 and 5.5.1, Nystrom, Game Programming Patterns, Dirty Flag, and Game Programming Gems 6, Catto §2.5 pp. 182–184 on clipping and roundoff and St. John §5.3 p. 437 on interval bounds.

## Serena full-page ink

Local Windows OpenGL run with Godot 4.4.1. Set SERENA_TEST_PROFILE to isolated and use a fresh APPDATA per run. For the reference compositor, extract GodivaStudio/machines/serena/SerenaInk.gd from commit dfcb3c2 into a temporary file outside the project. Point INK_ORACLE at that file. Run --path GodivaStudio --audio-driver Dummy --script ../Handoff/serena_ink.gd. The same script supports --headless. It compares RGBA bytes, dimensions and placement, including correction, rewind, skew, partial ribbon, clipping and inferred tint. All 64 comparisons passed in both modes.

For visible timing use --path GodivaStudio --fixed-fps 60 --audio-driver Dummy --script ../Handoff/serena_display.gd. Set SHOTS to a fresh directory for the final frame and textures. Compare the same script against a clean checkout of dfcb3c2. It seeds 48 lines, then types 24 letters through the powered mechanism. Frame times are wall time through frame_post_draw under a fixed simulation step. They exclude keyboard hardware and display scanout.

| 3,077 impressions at completion | Original median | Retained median | Original p95 | Retained p95 |
| --- | ---: | ---: | ---: | ---: |
| Contact frame | 211.59 ms | 12.41 ms | 240.49 ms | 13.81 ms |
| Key to rendered frame | 233.47 ms | 26.59 ms | 263.22 ms | 29.02 ms |

The final platen and reader RGBA images matched byte for byte. One control pixel outside the paper varied by one red level in the desktop screenshot. Both displays share the ordinary ink. The blue diagnostic reader uses an independent compositor. The separate full-page benchmark starts with 3,072 marks and adds 24 overstrikes. Median compositor time went from 123.92 to 7.83 ms in the graphical parity run, excluding the image comparison. This is a local measurement on one machine.

## Godiva paper mesh and Return

The current builder fills packed position and UV buffers in the original row order, then submits them with the cached strip indices through SurfaceTool.create_from_arrays. Godot still generates the normals and tangents. Each rebuild creates a fresh mesh for the paper picker.

Use an isolated APPDATA and set GODIVA_BENCH_PROFILE to the same directory. Set PAPER_ORACLE to a trusted copy of GodivaStudio/Machine.gd from commit 4ffca56 outside the project. Run Godot 4.4.1 with --headless --path GodivaStudio --fixed-fps 60 --audio-driver Dummy and the following scripts.

- ../Handoff/godiva_benchmark.gd with --quit-after 2500 alternates the original and updated builders on the same desk, reversing the order on the second pass. The timing is for the synchronous Return command. It excludes animation and display latency. Without PAPER_ORACLE the script measures only the current desk.
- ../Handoff/godiva_mesh.gd with --quit-after 1800 compares the packed bytes of positions, normals, tangents, UVs and indices plus bounds on 24 returns and 168 additional poses. The poses include both stocks, positive and negative skew, side offsets, support travel, sheet pull and pinned postcard bends.

The final local Windows preview measured 24 returns per builder. Median Return fell from 14.79 to 11.15 ms and p95 from 16.40 to 13.06 ms. Median index submission fell from 2.60 to 0.36 ms. Sampling fell from 4.75 to 3.72 ms. Normal generation remains the largest part at 6.13 ms. Host load affected timings, so compare paired runs.

For the rendered comparison run ../Handoff/godiva_return_views.gd with graphics enabled and SHOTS set to a fresh folder. Use the same script on the original project. Both runs fix the return duration at 0.37 seconds for the moving capture because gesture timing otherwise depends on typing cadence. The front, angled and cutaway views matched pixel for pixel at rest, halfway and settled.

## Hilda escapement graph

Run ../Handoff/hilda_graph.gd in a disposable APPDATA with HILDA_QA=isolated. Set GRAPH_ORACLE to a trusted copy of GodivaStudio/machines/hilda/HildaStudy.gd from ea596ff outside the project. Use Godot 4.4.1 with --path GodivaStudio --audio-driver Dummy --quit-after 1600. Set SHOTS to an existing directory for screenshots. Headless mode runs the numerical comparisons. The graphical run also alternates the old and new draw callbacks on the same chart.

The curve uses the eight experiment controls, drawband extension, selected time window and chart width. On a cursor move, the chart reuses its 101 points and guides. It still interpolates the marker between adjacent points. The live mechanism computes the exact pose independently of the graph.

The local Windows preview measured 240 draws per method across full stroke and holding impact. Plot callback median fell from 2.854 to 0.158 ms and p95 from 5.447 to 0.344 ms. The original sampled 102 or 103 poses per draw. The cached draw sampled zero on cursor moves. These timings cover the drawing callback, excluding the mechanism update and GPU presentation.

All 22 curves and guide sets matched byte for byte, including changes to settings, width and stock. The 1,212 cursor poses included 264 rebound samples. The test also checks first impact, peak, separation, rebound and recontact for the four-tooth skip. All 13 graph captures matched exactly. The clearance sweep found no unintended crossings in the five test configurations.
