# Serena’s horizontal controls

Page numbers below refer to PDF pages in the copies under [References/Serena/Documents](../../References/Serena/Documents/).

| Control | IBM evidence and interpretation |
| --- | --- |
| EXP | Operating Instructions p. 10 and Service Manual pp. 9, 133. The express shoe engages the return clutch. The carrier runs left at return speed on the same line until release or contact with the left stop. |
| Margins and line lock | Operating Instructions pp. 7–8 and Service Manual pp. 6, 227–228. Push and slide the stops. The left stop cannot cross the carrier pointer. The service check calls for the bell 10–12 spaces before the right margin. At the right stop the selector interposers lock. Space and Tab can pass the stop. MAR REL permits typing through the right stop or backspacing/returning through the left stop. The physical stop settings stay put. |
| Tab rack | Operating Instructions p. 9 and Service Manual pp. 9, 147–148. SET and CLR act at the carrier. Holding CLR through a return or express backspace clears the traversed stops. Tab and Return can interrupt each other. The rotary-backspace rack needs two spaces of approach for reliable tabulation. IBM recommends resetting stops when changing pitch and identifies numbered 10-pitch marks for shared positions. |
| Pitch and pointer | Operating Instructions p. 7 and Service Manual p. 9. Rearward selects 10 CPI and forward selects 12 CPI. The upper margin scale is 10 pitch and the lower is 12. The red pointer indicates the next impression. Owner photo 1000162732 locates the selector in the outer left rear slot. |

The Blender model parents both sliding stops to the release rack and the pointer, tab lever and line-lock bracket to the carrier. The internal parts depict their operating relationships. Pivot stations, angular excursions, gong shape and blade silhouettes are estimates. Each tab stop has its own movable blade on the common shaft. The model uses regular 12-pitch blade spacing and the nearest blade for a 10-pitch setting. The IBM universal rack has irregular spacing and closely paired blades at certain positions.

## Inspecting the carrier return

Select **Carrier return drive**, turn the motor on, choose **Right test position** and set playback to **¹⁄₁₆ speed**. Press Enter to see the platen index and the carrier travel to the left margin. Choose **Return clutch close-up** and scrub the last cycle to see the nylon shoe tighten the spring against the pinion hub. The operational shaft and its driving arbor keep turning after the shoe releases.

Repeat from **Right test position**. Hold Ctrl+Backspace for EXP and release it partway. Its separate shoe drives the same pinion and drum until release or the left stop, without feeding the paper. Ctrl+Enter operates Index, feeding the platen while the carrier stays in place.

For a tilted view, run the operation before powering down. Follow the cabinet service sequence, refit the platen, tilt the chassis and switch to either return inspection view. **Replay return mechanism** and the scrubber illustrate the last completed Return, EXP or Index. The cabinet keeps its actual service pose, the motor stays off and the live document stays at its service position. This recording lasts for the current session.

The return clutch, its cam and follower, drum and corner pulleys follow IBM's carrier-return drawings. The overbank guide, bellcrank, unlatching link and keeper carry the left-margin trip back to the clutch. Rod stations, spring travel, gear proportions and operating phase are estimates. The torque limiter has reconstructed geometry and its slip force is uncalibrated. [IBM service manual, carrier return](<../../References/Serena/Documents/IBM Selectric service manual.pdf#page=107>) · [EXP](<../../References/Serena/Documents/IBM Selectric service manual.pdf#page=133>)

## Inspecting a single escapement

Choose **Single-character escapement**, select 10 or 12 pitch, turn on the motor and pause the live cycle. Press M and use **Step live cycle**. After impression the trip withdraws the pawl. Its spring shifts the pawl one tooth while the carrier is still held. The pawl reseats, then the carrier catches up under mainspring tension. Repeat at the other pitch to compare 2.540 mm and 2.117 mm of travel. The camera follows the pawl. Zoom out and orbit to see the torque bar, trigger, trip link and opposed cord runs.

To advance by hand, tilt the chassis through the service procedure and engage a letter using the lockout bail in **Cycle clutch and handwheel**. Switch to **Single-character escapement** and use **Step live cycle** to turn the handwheel three degrees per press. The shaft holds its angle between steps. In powered operation, press Insert after typing, then retype the glyph. The correcting mechanism offsets the trigger so it misses the torque bar. The carrier stays at the correction position. A space also clears an armed correction without advancing.

The model follows IBM's switch-pitch rack (PDF pp. 71–72), pawl operating sequence and knockoff (77–81), opposed drums and cords (82), rotary-backspace pawl (83), and correction trigger (216–217). The ratchet pitch and carrier displacement use physical dimensions. The cam contour, timing, linkage stations and spring deformation are illustrative. The spring animation shows winding direction and its anchor, without a calibrated force law. [IBM service manual](<../../References/Serena/Documents/IBM Selectric service manual.pdf#page=77>)

## Watching the powered spacebar

In **Internal overview**, power on, pause the live cycle and press M. Step the cycle a few times, then tap Space while M is still printing. The filter-shaft interlock holds the spacebar interposer before it can place the latch under the operational follower. Finish the print cycle to release Space. During the next half-turn the follower draws the latch down, the latch lever's adjusting screw operates the escapement trigger, and the carrier advances without an impression. Type M again to see one blank column between the two impressions.

Space and Backspace use the same double-sided operational cam. Return and Index use the adjacent single-sided cam. The reconstruction follows the pivoting interposer in figure 3. IBM also illustrates an earlier sliding-cam interlock. Serena's installed revision, exact pivot stations, and within-cycle timing are inferred. [Operational cams, PDF p. 91](<../../References/Serena/Documents/IBM Selectric service manual.pdf#page=91>) · [Spacebar and interlock, PDF pp. 99–101](<../../References/Serena/Documents/IBM Selectric service manual.pdf#page=99>)
