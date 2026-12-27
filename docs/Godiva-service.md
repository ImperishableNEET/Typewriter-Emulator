# Godiva | Hermes 3000 service edition

Local 0.5.0 Windows build. Select Godiva and open Settings → Machine.

## Try a service check

1. Open **Service settings**. Try **Uneven bar**. The ends read 2 and 5 mm, both individually in range. Their 3 mm spread still fails the 1.5 mm check. Bring each end to 4 mm. Compare Q, H and L. Their travel percentages differ because the bars swing on different radii.
2. Choose **Weak pull**. The rightward check passes but the restraining force falls below 400 gram-force. Raise pull to 5.2 N. With assumed 0.65 N drag the readings should be about 597 and 464 gram-force.
3. Try a 16 mm return interval. Select **Apply for session**. In the cutaway, slowly bring a typebar to the platen and back away. The first catch holds through a short reversal. The second completes the 2.5 mm space. Return to **Service settings → Restore defaults → Apply for session** when finished.

Cancel discards the preview. Only in-range readings can be applied. Settings live with this machine instance. They do not travel with a saved document. Pull drives escapement steps and initializes the tooth study. The displayed timings model a standard stroke. Return interval governs the manual return trigger. The full-speed keyboard uses timed release.

## Diagnose a symptom

**Escapement faults** uses an independent paper strip. Try QHL with Normal, Skip and Pile. The trace gives pitches after each strike. Two pitches leave a gap. Zero on an ordinary letter puts the next impression in the same place. Dead keys intentionally stay put. See [fault notes](escapement-faults.md).

**Escapement** isolates one cycle. Compare Rest, Transfer and Next tooth. Try the rear view, then switch on Profile stiffness. The two rates change with contact width. Apply 1 and Apply 10,000 affect the study specimen only. Reset wheel between materials. See [contact audit](materials.md).

## Evidence boundary

The early case and later service drawings describe different revisions. The working adjustments use the HP-2/66 checks on printed pp. 60–65 and 71 as reference targets. Left and right trip are interpolated across the segment. The initial advance remains fixed at 0.4 mm. No screw-pitch conversion, live screw manipulation or measured spring calibration is implied.

The model is suitable for studying sequence, troubleshooting and comparing settings. The actual dog edges, metallurgy, friction, impact damping, support compliance and wear rates remain undetermined. The elastic trials exceed the assumed hardness. Do not infer actual damage or service life from the study.

For future calibration the most informative evidence would be an axial macro view with a scale, both loaded contact marks, assembled pull in each direction and a timed rebound sequence. No measurement is needed to use this edition.

Windows executable SHA-256
8D216419E8D15A6D26D9C0D3A0148D2DCBA2F22777CEE9CDD41E6DA11F4F984E
