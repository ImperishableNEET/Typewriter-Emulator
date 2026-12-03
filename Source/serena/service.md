# Serena's service bench

Page references are one-based PDF page numbers. The adjustment parts manual also prints its own page numbers, two pages earlier than the PDF numbers.

## Service controls

Switch off the motor and let the machine come to rest. Under **Service parts**, select **Open cover** if the cover is closed, then select an assembly to park it. Select the same assembly again to refit it. Choose **Service view** for a wider framing when useful. The free camera remains available throughout. Wait for each movement to finish before starting the next one.

- Set the element to lowercase before switching off. The typing element and ribbon cassette each lift separately. For an operator-style change, use **Load ribbon & tape** and the corresponding load lever. The assembly inspection menu also lets you park the cassette and spools to expose their mounts.
- The keyboard's ON/OFF rocker works by click or drag. Switch it to OFF and let the drive stop before handling service assemblies.
- Center the carrier and move the margin stops clear of it. **Service parts** offers **Center carrier for service** and **Move margin stops to track ends**. The simulator accepts a carrier within 120 transport units of center and at least 120 units from either margin. These clearance thresholds are estimates.
- Remove the sheet, pull the bail and paper release forward, open the top cover and pivot the rear paper table back. Press the rear paddle on each platen latch and lift the platen by its rubber body. The **Platen** menu action releases or locks both latches as part of removal or installation.
- Pull each center-cover release forward. Latch the left margin lever, right margin lever and red pointer up individually. Lift the upper cabinet with its hinged cover attached. The simulator parks the assembly beside the machine, leaving the chassis clear. Lift out the rear vent grille. Refit the platen and lock both latches. Pull the bottom-cover release forward and tilt the chassis upward within the stationary pan.
- To reassemble, lower the chassis and seat the bottom release. Release both platen latches and lift the platen. Refit the grille and upper cabinet, lower both margin levers and the pointer, and seat both center-cover releases. Refit and lock the platen, return the paper table forward and restore the bail and feed controls.
- The separate **Bottom pan** action provides a simulator inspection view of the underside. Return the paper table forward before using it, and reseat the pan before starting cabinet service.
- Right-click during a drag to return the part to its starting position. Refit the parked assemblies and secure both platen latches before closing the cover or switching the motor on.

While parts are parked, diagnostic carrier relocation and cycle replay are unavailable. Opening a saved session starts with the assemblies seated. The lift and park positions provide room to inspect each assembly. [Service controls source](../../GodivaStudio/machines/serena/SerenaService.gd) · [Desk controls source](../../GodivaStudio/machines/serena/SerenaDesk.gd)

## Model assemblies

The model groups the lift-off typing element separately from the spindle and rocker. The ribbon cartridge and left and right correcting-tape spools have their own mounts. The platen assembly carries both knobs and has a latch at each end. The index ratchet has a separate transform so the platen-variable control can turn the platen independently. The case shell and bottom pan are separate from the drive motor and belt. The drive geometry approximates the later motor, pulley and centrifugal-clutch arrangement. [Serena model source](build_serena.py)

## Hand paper handling

IBM’s loading instructions show the bail swung forward, the sheet aligned at the rear guide, and **Index** feeding the paper. The simulator stages the sheet beside the machine and seats it when dropped at the platen. The knobs and **Index** then advance it. The left knob’s inward press uncouples the ratchet for fine positioning. The paper release lever lifts feed pressure for sliding, squaring, or removing the sheet. [IBM operating instructions, inserting and releasing paper](https://publications.lexmark.com/publications/pdfs/2007/typewriters/Selectric_2.pdf#page=6) · [Platen variable and line finder](https://publications.lexmark.com/publications/pdfs/2007/typewriters/Selectric_2.pdf#page=16)

The virtual bail rollers slide independently, with stops at the ends of the rail and clearance between the rollers. The drag path, snap ranges, and lateral and skew limits are simulator estimates. Impressions are saved relative to the sheet, so repositioning paper moves its typed marks with it and dropping the same sheet at the platen restores its registration.

The service poses group related parts for inspection. The Level 3 cabinet controls follow the sequence on IBM service manual PDF p. 265. Lever travel, parking positions and chassis inclination are reconstruction estimates. The IBM parts drawings show groups spread out to identify components, and the service manual provides the removal dependencies.

## Operator access

Opening the hinged top cover gives access to the typing element and consumables. IBM calls the removable ball the *typing element* and the assembly that carries it the *carrier*. The rocker, tilt ring, and rotate shaft stay with the carrier when the element comes off. [IBM operating instructions, PDF p. 5](../../References/Serena/Documents/IBM%20operating%20instructions.pdf#page=5) · [IBM adjustment parts manual, PDF p. 67](../../References/Serena/Documents/IBM%20adjustment%20parts%20manual.pdf#page=67)

| Assembly | IBM procedure and dependencies |
| --- | --- |
| Typing element | Release Shift Lock. Raise the latch on the cap fully and lift the element straight up off its post. For installation, orient the cap triangle toward the platen, lower the element onto its post, and close the latch. [Operating instructions, PDF p. 5](../../References/Serena/Documents/IBM%20operating%20instructions.pdf#page=5) |
| Ribbon cartridge | Center the carrier, turn off the motor, open the cover, and leave the paper bail against the platen. Move the ribbon load lever to its load stop and lift the cartridge vertically by both front corners. On installation, seat it between the spring clips, thread the leader through the guides, take up the leader, and return the lever to the type position. [Operating instructions, PDF p. 18](../../References/Serena/Documents/IBM%20operating%20instructions.pdf#page=18) |
| Correcting tape | Move the tape load lever to the right. Twist the supply spool slightly clockwise and lift it out, then remove the take-up spool. On installation the supply spool sits on the left, the take-up spool on the right, and the tape passes through the guide and behind the separator wire and right guide or roller. Close the tape load lever before typing. The two load levers interlock, so return one to its type position before operating the other. [Operating instructions, PDF p. 20](../../References/Serena/Documents/IBM%20operating%20instructions.pdf#page=20) · [IBM Selectric service manual, PDF p. 217](../../References/Serena/Documents/IBM%20Selectric%20service%20manual.pdf#page=217) |

## Service access and further disassembly

The platen is a service removal in these references. Release the paper feed tension and clear the bail and paper table before lifting the platen. Press the rear of both platen latches down, then lift the platen as an assembly. The exploded view identifies individual shaft, knob, and ratchet parts for separate servicing. [Service manual, PDF pp. 158 and 265](../../References/Serena/Documents/IBM%20Selectric%20service%20manual.pdf#page=158) · [Parts manual, PDF p. 80](../../References/Serena/Documents/IBM%20adjustment%20parts%20manual.pdf#page=80)

IBM's Level 3 cover procedure calls for centering the carrier, moving the margin stops clear, pulling the paper release and bail forward, raising the top cover, and pivoting the paper table back. With the platen removed, pull both center-cover release levers forward, latch both margin levers and the red pointer up, then lift the hinged top cover and center cover together. IBM next lifts the vent grille, reinstalls the platen, and releases the bottom cover so the chassis can tilt within it. The exploded view depicts the top and center covers apart to identify their hinges and fasteners. The service procedure keeps the two covers attached for this lift. [Service manual, PDF p. 265](../../References/Serena/Documents/IBM%20Selectric%20service%20manual.pdf#page=265) · [Parts manual, PDF p. 70](../../References/Serena/Documents/IBM%20adjustment%20parts%20manual.pdf#page=70)

Carrier and rocker extraction requires further service work after the platen, deflector, feed rolls, and cardholder are out. IBM calls for disconnecting the tilt and rotate tapes, releasing rotate spring tension, disconnecting transport cords and the velocity cable, and clearing the escapement bracket and print shaft before lifting the carrier. Print-shaft extraction varies with revision. A-frame paper-feed removal has its own sequence for the index linkage, springs, and dual-pitch controls. [Service manual, PDF p. 265](../../References/Serena/Documents/IBM%20Selectric%20service%20manual.pdf#page=265) · [Service manual, PDF p. 274](../../References/Serena/Documents/IBM%20Selectric%20service%20manual.pdf#page=274)

In the later drive illustrated by IBM, the shaded-pole motor's centrifugal clutch engages the motor pulley after startup. The belt drives the cycle-clutch pulley hub, which supplies continuous drive to the operational shaft. The spring clutch engages the cycle shaft for half a revolution per typing cycle. IBM lists belt removal under the cycle-clutch and cycle-shaft service procedure. [Service manual, PDF pp. 11–12, Figs. 1–5](../../References/Serena/Documents/IBM%20Selectric%20service%20manual.pdf#page=11) · [Service manual, PDF p. 265](../../References/Serena/Documents/IBM%20Selectric%20service%20manual.pdf#page=265)

## Exploded views

| Diagram | Adjustment parts manual |
| --- | --- |
| Carrier, correcting cardholder and rocker, including gear and gearless tilt revisions | [PDF pp. 65–67, printed pp. 63–65](../../References/Serena/Documents/IBM%20adjustment%20parts%20manual.pdf#page=65) |
| 8XX/9XX covers and mounting, mechanism 05 | [PDF p. 70, printed p. 68](../../References/Serena/Documents/IBM%20adjustment%20parts%20manual.pdf#page=70) |
| Platen, mechanism 12 | [PDF p. 80, printed p. 78](../../References/Serena/Documents/IBM%20adjustment%20parts%20manual.pdf#page=80) |
| Paper feed, A-frame and tie-rod, mechanism 22 | [PDF p. 90, printed p. 88](../../References/Serena/Documents/IBM%20adjustment%20parts%20manual.pdf#page=90) |
| Selection, mechanism 23 | [PDF p. 92, printed p. 90](../../References/Serena/Documents/IBM%20adjustment%20parts%20manual.pdf#page=92) |
| Correcting system, including cradle, ribbon plate, tape feed and consumables, mechanism 26 | [PDF p. 95, printed p. 93](../../References/Serena/Documents/IBM%20adjustment%20parts%20manual.pdf#page=95) |

The owner photographs establish the blue exterior, hinged cover, visible fittings, and dual-pitch controls. The 8XX drawings and Level 3 procedure are reconstruction references. Serena's exact model number, cover release details, internal revisions, and installed consumables remain unverified. [Serena reference inventory](../../References/Serena/README.md)

## Loading ribbon and tape in the emulator

Click or drag the cover at idle. Before servicing the machine, switch the motor off and wait for it to stop. Use **Load ribbon & tape → Center carrier**. The **Consumable guides** camera keeps the work in view, including parked parts.

- **Typeball.** Return to lowercase before powering down. Raise the latch and lift the element by its body. Drag it back to the marked seat, then close the latch. Ctrl-drag the parked element sideways to rotate it. The seat ring changes color when the index is aligned.
- **Ribbon.** With the paper bail down, swing the ribbon-load lever and lift then reseat the cassette. Drag the leader to each highlighted guide or click the guide. When the hub is highlighted, drag around it to take up slack. Return the lever to type.
- **Correcting tape.** Swing the tape-load lever. Lift the supply spool and then the take-up spool. Reseat the supply spool, thread the guides, reseat the take-up spool, then wind it. Return the lever to type.

The **Service parts** and **Load ribbon & tape** menus provide shortcuts through the same checks. Right-click ends the current grab. Clip tension, guide clearances, and the free leader shape are estimates. [Direct service verification](../../Baseline/Serena/service_pointer.gd)

## Mouse service of the paper feed

Choose **Paper-feed service** from the camera list. Each label follows its assembly through removal and refitting. You can orbit, pan or zoom while the parts are parked.

Center the carrier, open the cover and bail, release the paper, remove the sheet, and swing the paper table back. Release both platen latches and lift the platen. Drag the curved paper deflector upward. Lift the front and rear feed-roll shafts individually in either order. Lift the correcting cardholder and its mounting bracket from the carrier. Drag parked parts back to their seats in reverse assembly order. A right-click during a drag cancels the gesture. Lock the platen latches and return the table before loading paper again.

IBM groups the deflector and feed rolls in the first carrier-removal step and gives the cardholder and brackets a separate second step. The simulation uses the correcting chart (mechanism code 26), four rubber rolls per shaft, and one removable cardholder/bracket assembly. Serena’s exact bracket revision, roller spacing, shield outline and mounting dimensions remain estimates. The parking positions provide mouse access. [Service manual, PDF pp. 169–170](../../References/Serena/Documents/IBM%20Selectric%20service%20manual.pdf#page=169) · [Carrier removal, PDF p. 265](../../References/Serena/Documents/IBM%20Selectric%20service%20manual.pdf#page=265) · [Correcting cardholder chart, PDF p. 66](../../References/Serena/Documents/IBM%20adjustment%20parts%20manual.pdf#page=66)

## Selector tape service

After lifting the cardholder, choose **Tape path**. Drag the blue tilt tape terminal upward to unhook the tape and lay it in a loose coil. Grip the bronze spring rim and drag clockwise around it for one full circle. Watch the spring open and the amber tape sag. Lift the amber terminal to remove the rotate tape. To refit, return the amber terminal to its seat, turn the rim counterclockwise for one circle, then seat the blue terminal. Right-click cancels a held gesture and restores its starting state. The service menu also offers these operations in sequence.

IBM’s **Carrier and Rocker Assembly Removal**, steps 3–4, removes the tilt tape before releasing the rotate spring and removing the rotate tape. IBM’s separate rocker-only procedure on the same page has a different order. The replacement instructions describe the rotate tape below the tilt tape at the shared anchor, the T-end at the rotate pulley, about 3½ turns of spring setup, controlled take-up, and a lowercase **m** tension check. The simulation condenses threading, detent handling and spring setup into the two terminal gestures and a single screen turn. The percentage shows simulated working tension. Spring torque, Serena’s installed tape/rocker revision, loose tape shape and exact terminal geometry are unmeasured. [Carrier and rocker removal, PDF p. 265](../../References/Serena/Documents/IBM%20Selectric%20service%20manual.pdf#page=265) · [Rotate and tilt tape replacement, PDF pp. 271–272](../../References/Serena/Documents/IBM%20Selectric%20service%20manual.pdf#page=271)
