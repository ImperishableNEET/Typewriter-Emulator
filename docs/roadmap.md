# Simulation roadmap

The local Godot project includes Godiva (Hermes 3000), Hilda (Olympia SM9 De Luxe), and Serena (IBM Correcting Selectric II). It supports writing at all three desks, with machine-specific controls and sound. The priorities below apply to the working project. Check the tagged source and packaged build when describing a public release.

## Current features

Godiva’s carriage support geometry and service-key openings have been revised. The keywell now shows individual service-key stems, a chassis guide and a painted apron with clearance for the moving controls. The Shift balance springs keep their fixed hooks in place through the stroke. The model’s visible geometry can help identify the assemblies. Exact internal seat profiles and hidden linkage connections still need measurements from the physical machine.

The next Hilda milestone is a hand-driven carriage return. The operator should be able to index the paper, pause partway home, and finish the return from the visible lever. Later work covers continuous Shift, stroke inspection and replay, and service access grounded in photos of Hilda.

The app reopens the last selected desk. The startup regression covers all three machines, invalid preferences and the original Godiva diagnostic entry points. Serena’s detent close-up shows the selected glyph, recorded case, cycle position and live selector travel against the target. [Startup verification](../Baseline/VerifyStartupDesk.ps1) · [Detent view verification](../Baseline/Serena/detent_view.gd)

The packaged two-process test writes and finishes one sheet per machine, leaves a second draft mounted on each, closes on Serena and relaunches there. It compares draft pixels, finished pages, ribbon and correction-tape state, and verifies that the manuals share their stack while Serena retains her own. Godiva and Hilda preserve the good backup on the first autosave after recovery. [Packaged session verification](../Baseline/VerifyMediaPersistence.ps1)

Serena’s **Type element detents** replay can show a signed fixed rotate offset of up to one tooth in either direction. A full-tooth offset identifies the neighboring face. Fractional offsets show the head displacement against nominal cam timing and leave detent capture and the contact glyph unresolved. Tilt, selector travel and the original sheet stay intact. [Detent view verification](../Baseline/Serena/detent_view.gd)

**Preview slow spring take-up** shows the directional difference. The negative rotate of m can lag at contact while the positive rotate of w reaches its target and lags on the way home. The rate illustrates spring-driven motion. The cam trace remains nominal and detent capture remains unresolved. **Copy selector trace** captures either preview or the nominal stroke with explicit entry, impact and release rows. [Rotate diagnostics](../Source/serena/rotate-diagnostics.md)

The Windows candidate opens Hilda v0.2.1 and Serena v0.3.0 autosaves with their original draft pixels, finished pages and inspected control state. Both recover the same fixtures from backup when the primary has an invalid schema or is missing beside a truncated staged file. The first autosave preserves the backup, and the repaired primary opens on its own. The fixtures were generated inside the published Windows builds. [Published-session verification](../Baseline/Legacy/README.md)

Godiva and Hilda now use Serena’s staged save sequence. A Windows share lock reproduced an old Hilda bug where a denied primary replacement deleted the backup. The packaged regression verifies that Hilda and Serena retain both files on denial, retry successfully after unlock, and reopen the new primary in a fresh process. [Save-denial verification](../Baseline/Legacy/VerifySaveDenial.ps1)

The Windows release gate runs the three desk baselines, startup, tab stops, cross-desk persistence, historical fixtures, and save-denial tests against one executable. It checks the SHA-256 before each suite and after the final check. [Packaged release gate](../Baseline/VerifyCandidate.ps1)

The gate force-terminates Hilda and Serena at three save boundaries. A fresh process opens the previous draft while the replacement is still staged and opens the edited draft once the replacement is published. The previous backup stays byte-identical across all six cases. [Forced-exit verification](../Baseline/Legacy/VerifyForcedExit.ps1)

## Next priorities

1. **Measure take-up and partial-tooth detent capture.** Compare positive and negative rotate strokes with the nominal, fixed-index and qualitative take-up traces. Record head motion and detent entry against shaft phase before assigning a mechanical result to any fractional offset. [Rotate diagnostics](../Source/serena/rotate-diagnostics.md)
2. **Verify the final distribution archive.** Run the release gate against the executable extracted from the actual archive. Keep graphical and audio checks alongside the headless results. [Publication checklist](publication.md)
3. **Improve sounds heard during ordinary typing.** Prioritize isolated performances for adjacent actions that are easy to confuse. On Godiva and Hilda, start with Space, Backspace, and short and full returns. On Serena, start with standalone Index, Space, Backspace, and both directions of Shift. Retain the proven print samples and record the precise action, cut times, and reuse terms of any replacement. Check the result at normal speed and while stepping the mechanism. See the [machine recording roadmap](machine-sound-roadmap.md) and [Serena event inventory](serena-sound-coverage.md).

## Paper fidelity

Keep the paper-edge baseline below while improving how the machine registers thin sheets, stiff cards, and carbon at the platen. Capture a comparison that shows the paper edge and impression together before adding a contact model for stock thickness or platen compression. Treat ribbon residue as a separate effect with its own evidence, including whether it can transfer to the next sheet.

## Paper edges and bare-platen strikes

Godiva, Hilda and Serena now limit impressions to the mounted stock at contact. Moving the margins outside a postcard's edges allows the machine to strike the bare platen and advance the ribbon. If a character overlaps the card, only the covered part prints. Hilda applies the same clipping to carbon. Serena supports 6 × 4 inch postcards at 10 and 12 pitch and clips lift-off correction to the card and the ink it touches.

The model uses the registered paper rectangle and the rendered character footprint. It does not accumulate ribbon residue on the platen or solve compression where the stock crosses the strike point.
