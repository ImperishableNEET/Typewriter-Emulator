# Typewriter Emulator

I photographed what my Olympia SM9 De Luxe, Hilda, typed and recorded how her keys sounded. Those impressions and recordings are what you see and hear when you type on her in this emulator. You can also sit down at Godiva, my French Canadian Hermes 3000. My third machine, Serena, is a blue IBM Correcting Selectric II. Open her cover and slow down a strike to watch the type element select a character, or backspace and lift an impression with the correction tape.

[Download the Windows release](https://github.com/ImperishableNEET/Typewriter-Emulator/releases/latest) · [MIT code license](LICENSE) · [Model and audio licenses](ASSETS.md)

## What’s new in 0.5.0

Try the same line on all three machines, then open the service controls to see how each one advances or corrects the page.

- [Godiva](docs/Godiva-service.md) shows how the universal bar trips the escapement and how a stroke can skip a space or pile letters together.
- [Hilda](docs/Hilda-service.md) connects a hand return to the drawband and mainspring. Inspect the loose dog and watch the carriage settle.
- [Serena](docs/Serena-service.md) lets you compare pulley drag and spring tension, reproduce misprints and try a simulated repair.

The service experiments use estimated loads and material properties. They cannot establish a repair diagnosis for a particular machine. See the [release checks](docs/0.5-checks.md) for coverage and limitations.

## See and hear the three desks

[Watch the 18-second demo with sound (MP4)](https://github.com/ImperishableNEET/Typewriter-Emulator/releases/download/v0.5.0/Three-desks-v0.5.0.mp4) · [Download Windows x64 (ZIP)](https://github.com/ImperishableNEET/Typewriter-Emulator/releases/download/v0.5.0/Typewriter-Emulator-v0.5.0-Windows-x64.zip)

Each desk types its name and returns to the start of the line. Watch the paper travel on the two manuals. On Serena the paper stays put and the type element travels instead.

| Writing desk | Inside the machine |
| --- | --- |
| [![Godiva typing on a fresh sheet](docs/screenshots/godiva-050.jpg)](docs/Godiva-service.md) | ![Godiva’s exposed typebars and ribbon spools](docs/screenshots/godiva-open.png) |
| [![Hilda with her paper support extended](docs/screenshots/hilda-050.jpg)](docs/Hilda-service.md) | ![Hilda’s selected linkage highlighted in amber](docs/screenshots/hilda-linkage.png) |
| [![Serena with the cover raised](docs/screenshots/serena-050.jpg)](docs/Serena-service.md) | ![Serena’s carrier during a correction strike](docs/screenshots/serena-correction.png) |

### Serena up close

| Original Correcting Selectric II | Emulator |
| --- | --- |
| ![Serena with the original blue case and New Bedford service plaque](docs/screenshots/serena-workshop.jpg) | ![The blue cabinet and keyboard in the emulator](docs/screenshots/serena-case.png) |
| ![The real Prestige Elite 72 element and ribbon cartridge](docs/screenshots/serena-real.jpg) | ![Simulated type element, ribbon cartridge and correction spools](docs/screenshots/serena-ribbon.png) |

[Godiva’s service keys and keywell](docs/screenshots/godiva-service-keys.png)

## Run

Open `GodivaStudio/project.godot` with Godot **4.4.1** and press **F6** with the desk scene open, or **F5** to run the project. The project includes all three runtime models and the imported source assets Godot needs. Initial import builds the local cache. Blender is optional.

Choose **Machines → Hilda**, then **Open cover** and **Type pangram**. You can type, click a cap, hold Shift for its other face, or open **Key guide**. The **Olympia layout** maps physical computer key positions to Hilda’s photographed caps. Ctrl+Alt+Shift with Q, H, T or P gives ¼, ½, ¾ or ¢. Godiva has her own bindings under **Machine controls**. Each desk keeps its mounted draft. Godiva and Hilda share a finished-sheet stack. Serena keeps her own stack.

[Full Olympia keyboard proof](docs/Keyboard%20proof.png) · [Hilda’s recorded strikes](docs/Recorded%20strikes.md)

On Hilda, choose **View → Carriage close-up** for the return lever, spacing selector and platen knobs. Enter returns the carriage. The selector offers single, 1½, double and free settings. Turn either knob to move the sheet, or use Alt+Up/Down for a half-line adjustment.

To register a form between lines, Ctrl-drag Hilda’s left platen knob or drag it outward first and then turn it. Release it at the desired height. The next carriage return preserves that baseline offset. Right-click during the adjustment to cancel.

Use the paper rest control below Hilda’s desk to fold, raise, or extend the graduated support. The mounted sheet follows it as it rises. [Hilda’s revised ivory cover and extended paper rest](docs/Hilda%20paper%20support.png)

On Godiva and Hilda, **Ctrl+.** clears all tab stops, **Ctrl+=** sets a stop at the current column, and **Ctrl+-** clears that stop. Press **Tab** between entries to type aligned columns. You can also click Hilda’s **set** and **clear** keys beside the spacebar and her **TAB** key at the top right. [Hilda’s typed table](docs/Tab%20stop%20proof.png) On Serena, use **Ctrl+=** to set a stop and **Ctrl+-** to operate the clear control.

The app reopens the last desk selected from **Machines**. On Serena, replay a print stroke in **View → Type element detents** to compare a fixed rotate offset or slow spring take-up, or copy the modeled selector trace.

## Paper and margins

Drag the free end of the sheet on Hilda or Serena, or load Godiva’s one-roller postcard. Ctrl on release holds a bend. Double-clicking the mounted sheet or selecting **Straighten sheet** reseats it. Godiva’s flying margins and Hilda’s riders use the same carriage travel on a postcard and on letter paper. Serena’s margin stops run across her 13-inch scale at either pitch.

[Compare the paper pulls on Hilda and Serena](docs/paper-contact-review.jpg) · [Simulation roadmap](docs/roadmap.md)

## Build and verify on Windows

Install Godot 4.4.1 and its matching Windows export templates. From the repository root in PowerShell, set `$godot` to the console executable.

```powershell
& $godot --headless --path GodivaStudio --import
& ./tools/Test-Source.ps1 -Godot $godot
New-Item -ItemType Directory -Force build | Out-Null
$exe = Join-Path (Resolve-Path build) 'Typewriter Emulator.exe'
& $godot --headless --path GodivaStudio --export-release 'Windows Desktop' $exe
& ./Baseline/Godiva/Verify.ps1 -Godot $godot -Executable $exe
& ./Baseline/Hilda/Verify.ps1 -Godot $godot -Executable $exe
& ./Baseline/TabStops/Verify.ps1 -Godot $godot -Executable $exe
```

Tests use a temporary Windows profile to protect mounted drafts. The optional Windows Wooting bridge can be compiled with MinGW using the command at the top of [wooting_touch.c](Source/wooting_touch.c). It uses the operator’s locally installed analog SDK. The default checkout uses simulated touch.

## Assets and edition differences

The public-source edition uses a synthesized Godiva backspace and authored timing defaults. Hilda uses six takes extracted from the owner’s recording. The public tree contains derived impressions, cropped proof images and machine sounds. The owner’s original photographs, raw phone video and research records stay in the authoring archive.

The [Blender builder](Source/hilda/build_hilda.py) generates Hilda’s editable scene and runtime GLB. To create both, run `blender --background --factory-startup --python-exit-code 1 --python Source/hilda/build_hilda.py` with Blender 5.0.1. The Godiva runtime uses `assets/machine.json` and `assets/machine.bin`. Her private editable scene contains embedded research and reference materials. The extraction scripts for Hilda document the optical and audio processing and require the original owner media to regenerate the shipped derivatives.

See [asset credits and rights](NOTICE.md) before redistribution.
