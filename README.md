# Typewriter Emulator

Three typewriters from my desk, reconstructed in Godot. Type a line on the Hermes or the Olympia and the whole carriage moves under your hands. Switch to the IBM and the paper stays put while a little metal ball travels across the page.

**[Download for Windows x64](https://github.com/ImperishableNEET/Typewriter-Emulator/releases/download/v0.6.2/Typewriter-Emulator-v0.6.2-Windows-x64.zip)** · [Watch all three with sound (17 seconds)](https://github.com/ImperishableNEET/Typewriter-Emulator/releases/download/v0.6.0/Three-desks-v0.6.0.mp4) · [What’s new in 0.6.2](https://github.com/ImperishableNEET/Typewriter-Emulator/releases/tag/v0.6.2)

Extract the ZIP, open **Typewriter Emulator.exe**, and choose a desk from **Machines**. Each machine keeps its own draft. The app remembers where you left off.

## What’s new in 0.6.2

Godiva feeds the paper with less work on each return. Hilda keeps up with faster typing, saves drafts in the background and lets you trace a stroke across the escapement graph without recalculating the whole curve. Serena updates the ink where a letter strikes, even when the page is nearly full.

[Watch the three desks in motion (14 seconds, silent)](https://github.com/ImperishableNEET/Typewriter-Emulator/releases/download/v0.6.2/Three-desks-v0.6.2.mp4) · [Windows benchmark results](https://github.com/ImperishableNEET/Typewriter-Emulator/releases/download/v0.6.2/Benchmark.md)

## Wooting keyboards

On Windows, turn on **Wooting** in the bottom toolbar on Godiva or Hilda. Hover over the switch to check the reader status. The two manual desks share one preference and calibration. A faster printing keystroke produces a firmer strike. Use **Calibrate touch** under **Machine controls → Machine** on Godiva or **Machine → Touch, ink and sound** on Hilda.

Serena uses key travel to trigger the powered mechanism. Her switch is separate. The Windows ZIP includes the reader. Install the [Wooting Analog SDK](https://github.com/WootingKb/wooting-analog-sdk/blob/develop/docs/INSTALL.md) for live input. Ordinary typing remains available with simulated touch when the reader is unavailable.

## Read the type on the page

Point at a line and scroll to zoom in. Middle-drag to pan and double-right-click to reset. All three desks now follow the cursor from the first wheel step. The close view reduces glare while preserving the original ink on the page.

| Hermes 3000 | Olympia SM9 | Correcting Selectric II |
| --- | --- | --- |
| ![Godiva’s printed line](docs/screenshots/godiva-print-060.jpg) | ![Hilda’s printed line](docs/screenshots/hilda-print-060.jpg) | ![Serena’s printed line](docs/screenshots/serena-print-060.jpg) |

## See and hear the three desks

### Godiva · Hermes 3000

| My French Canadian Hermes with the hood off | Inside the emulator |
| --- | --- |
| ![Godiva with the removable hood beside her mint keyboard](docs/screenshots/godiva-real.jpg) | ![Godiva’s exposed typebars, ribbon and spools](docs/screenshots/godiva-open.png) |

**Try making a letter skip.** Open **Machine controls → Machine → Escapement faults** and type QHL on the test strip. Compare a normal stroke with **Skip** and **Pile**. Watch the mechanism leave an extra space or put two letters in the same spot.

[Writing desk](docs/screenshots/godiva-desk-062.jpg) · [Close view](docs/screenshots/godiva-detail-062.jpg) · [Service keys](docs/screenshots/godiva-service-keys.png) · [Godiva’s service guide](docs/Godiva-service.md)

### Hilda · Olympia SM9 De Luxe

| My Olympia with the return lever pulled across | Inside the emulator |
| --- | --- |
| ![Hilda’s ivory case, carriage and keyboard from above](docs/screenshots/hilda-real.jpg) | ![Hilda with her paper support extended and the carriage back at the left margin](docs/screenshots/hilda-desk-062.jpg) |

I photographed Hilda’s impressions and recorded her keystrokes. You can hear those recordings as you type and see the little differences between her letters on the page.

**Try a carriage return by hand.** Type a few words, pull the lever partway, pause, then finish the return. Open **Machine → Escapement study** to follow a single key through the linkage.

**Inspect the catch.** Choose **Rocker**, **Skip** and **Inspect tooth clearance**. Drag the stroke slider to 80% to see both pallets clear the wheel before the next catch.

[Watch the skip in slow motion](https://github.com/ImperishableNEET/Typewriter-Emulator/releases/download/v0.6.0/Hilda-escapement-v0.6.0.mp4) · [Clearance readout](docs/screenshots/hilda-clearance-060.jpg) · [Recorded strikes](docs/Recorded%20strikes.md) · [Key linkage](docs/screenshots/hilda-linkage.png) · [Hilda’s service guide](docs/Hilda-service.md)

### Serena · IBM Correcting Selectric II

| My Selectric with the New Bedford service plaque | Inside the emulator |
| --- | --- |
| ![Serena’s blue cabinet and black keyboard](docs/screenshots/serena-workshop.jpg) | ![Reconstructed cabinet, controls and keyboard](docs/screenshots/serena-case.png) |
| ![Prestige Elite 72 element and ribbon cartridge on the original machine](docs/screenshots/serena-real.jpg) | ![Simulated element, cartridge and correction spools](docs/screenshots/serena-ribbon.png) |

**Try diagnosing a misprint.** On my machine the ball would snap back toward two o’clock, and typing T and t could produce U, u, k or X. In **Service parts → Simulated repair**, clear the pulley rub first, then correct the indexing. Compare the letters after each change.

[Writing desk](docs/screenshots/serena-desk-062.jpg) · [Close view](docs/screenshots/serena-detail-062.jpg) · [Correction strike](docs/screenshots/serena-correction.png) · [Serena’s service guide](docs/Serena-service.md)

## Writing and repair

The [writing desk guide](docs/controls.md) covers keyboard layouts, tab stops, paper handling and margins. Godiva and Hilda share a stack of finished sheets. Serena keeps her own.

The service studies combine reference drawings with estimated dimensions, loads and material properties. Serena’s simulated repair explores one explanation for the misprints. The cause on the original machine is still unconfirmed.

[Release checks](docs/0.5-checks.md) · [Roadmap](docs/roadmap.md) · [MIT code license](LICENSE) · [Asset licenses](ASSETS.md)

## Build and verify on Windows

Open `GodivaStudio/project.godot` with Godot **4.4.1** and press **F6** with the desk scene open, or **F5** to run the project. The project includes all three runtime models and the imported source assets Godot needs. Initial import builds the local cache. Blender is optional.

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

The public-source edition uses a synthesized Godiva backspace and authored timing defaults. Hilda uses six takes extracted from the owner’s recording. The public tree includes selected photographs with metadata removed, derived impressions, proof images and machine sounds. The owner’s original photographs, raw phone video and research records stay in the authoring archive.

The [Blender builder](Source/hilda/build_hilda.py) generates Hilda’s editable scene and runtime GLB. To create both, run `blender --background --factory-startup --python-exit-code 1 --python Source/hilda/build_hilda.py` with Blender 5.0.1. The Godiva runtime uses `assets/machine.json` and `assets/machine.bin`. Her private editable scene contains embedded research and reference materials. The extraction scripts for Hilda document the optical and audio processing and require the original owner media to regenerate the shipped derivatives.

See [asset credits and rights](NOTICE.md) before redistribution.
