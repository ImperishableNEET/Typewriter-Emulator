# Godiva escapement fault bench

Open Settings → Machine → Escapement faults. Try QHL and compare the two strips.
Pitch count reports motion after each input. Strike 0 applies the experiment to
all inputs. Positive positions count from 1, including spaces.

* Normal puts the letters in columns 0, 1, 2.
* Skip delays the movable dog on the first stroke by 36 ms. The reference drive
  passes the first catch around 28.8 ms after transfer release. Columns 0, 2, 3.
* Pile limits transferred travel to 95% while preserving the impression.
  Q requires about 95.88% in this model, H and L require less. Columns 0, 0, 1.
  Space bypasses this trip limit. A failed advance on the last key leaves a
  risk of piling without producing a second impression. Dead keys are intentional.

Ames Supply Company, Basic Training Manual for Standard Typewriters (1968),
G-27 and G-29 inform the symptom distinction and comparative checks. Compare
universal bar travel across the keyboard with Space. Inspect rocker stops,
dog spacing, rack mesh and freedom of the wheel and pinion. Several faults
can produce similar marks. H-12 covers a standard Hermes. No adjustment
dimensions from that machine were applied to the portable.

The controls are experimental. The bench reuses one reference tooth cycle
per sample and existing per-key trip fractions. It holds ink alpha fixed for
comparison. No wear progression, live fault injection or changes to the draft.
Run Handoff/fault_sweep.gd with Godot 4.4.1 against the GodivaStudio project
or exported main pack with SHOTS set to an existing directory and isolated
APPDATA. Check FAULT_SWEEP_OK and inspect fault-{normal,skip,pile}.png.

## Hermes service cross-check

Hermes 3000 & Media 3 Typewriter Repair Bible, printed HP-2/66 pp. 60–62,
64–65 and HP-2/71 pp. 89, 91, 94–95. The 1966 G6 drawings pp. 6 and 11
agree on trigger spacing and first pickup. Both editions postdate Godiva.

* The exported pivot fractions already encode 4 mm of chord travel at the
  face (rig_rigid_action.py). Universal-bar throw now uses the remaining
  chord instead of linear key depth. This is a geometric proxy for the
  platen gap. It does not measure a signed gap on the actual machine.
* At slow hand pickup allow 0.4 mm of initial carriage movement (0.3–0.5).
  After an impression hold the first catch through reversals until the
  slug has retreated 13.5 mm from pickup. This is the midpoint of 11–16,
  measured here with the face radius as a proxy for the slug base.
  Unprinted drags remain reversible previews. Ordinary keyboard strokes
  retain the time-based spring model.
* Left and right trip are test-sheet inputs in mm. Interpolate across
  segment pivot X, then invert the chord for each key. Aim for 4 mm,
  check 2–5 mm and at most 1.5 mm difference. Try Pile, then raise both
  ends to 5 mm to see Q recover. These are resulting gaps, not screw turns.
* The drawings distinguish centering and free pivots (E), side balance
  (D), and common pickup (C). Check anchor stop again after changing C.
  Static inspection still needed for side play, groove centering, loose
  dog clearance (0.6 mm), fixed dog rest (0.2 mm in 1966 vs 0.2–0.4 in
  1971), and anchor end stop (0.1 mm). No Delrin hardware assumed.
  The fitted dog angles and sampled rocker linkage remain approximations.

Handoff/trip_sweep.gd uses the same environment as fault_sweep. It checks
the inverse mapping across 44 bars and a cutaway L pull, reversal, second
trigger and release. Expect TRIP_OK 44, one impression and one 2.5 mm pitch.
