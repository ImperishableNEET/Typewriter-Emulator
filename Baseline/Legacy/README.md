# Published Hilda and Serena session compatibility

The fixtures were generated inside the embedded game packs of the tagged Windows releases with Godot 4.4.1. The capture script used the desks' own typing, sheet and save operations in isolated profiles.

| Fixture | Release archive SHA-256 | Contents |
|---|---|---|
| `v0.2.1.hilda` | `a583a73bd9791b6fbc2d784a3ffb00323ee6c29a37d5fb8f20e6cd5cb8b59973` | Finished “hilda” sheet and mounted “open” draft. |
| `v0.3.0.serena` | `6bade7bc881ce1da2b5a7083a6a304406f8c8de2d319da4de3680e6f927681b5` | Finished “serena” sheet with a corrected strike, plus a two-line draft at 10 pitch and 1½ line spacing. |

The expected snapshots contain the original draft pixel and finished page digests, the draft position and the controls each fixture exercises. Serena's snapshot also records film and correction-tape advance. Keep the fixtures and snapshots frozen when changing the emulator.

Run against an exported Windows candidate from the project root:

```powershell
& ./Baseline/Legacy/Verify.ps1 -Godot $godot -Executable $candidate
```

Omit `-Executable` to check the imported source project. The verifier opens each fixture as the active desk autosave. It then tries a separate isolated profile with an invalid primary and the historical fixture as backup. The first autosave after recovery must replace the primary and preserve the original backup bytes. A third process opens the replacement primary with the backup set aside and compares the same snapshot. Each case prints a `LEGACY_…_OK` marker and a log path.

An additional profile simulates the files left by an interrupted save. It starts with a missing primary, a truncated staging file and the historical backup. The desk must restore that backup and preserve it while rewriting the primary.

`VerifyForcedExit.ps1` runs the real Hilda and Serena save paths in separate processes and terminates each process at three boundaries. It stops after opening the empty staging file, again after staging the previous primary, and again after publishing the replacement. Each case seeds its own isolated profile. A fresh process checks the draft pixels and archive, and the harness checks the primary, backup and staging files. These checks cover process termination between filesystem operations.

On Windows, run the separate save-denial check against the same candidate:

```powershell
& ./Baseline/Legacy/VerifySaveDenial.ps1 -Godot $godot -Executable $candidate
```

In isolated profiles, a Windows file-sharing lock prevents the actual save from writing its staging file or replacing the primary. The test compares the original primary and backup bytes, unlocks the file, retries from a fresh process, and verifies that the preceding primary rotates into the backup. A separate process opens the retried save and compares its draft pixels, finished sheet and control state. This exercises the save code under real I/O failures. The interrupted-save fixture separately checks recovery from a known on-disk state.

## Reproduce a capture

Verify the Windows release ZIP against the corresponding hash above and extract it to a temporary directory. In a separate PowerShell session, point `$releaseExe` to the extracted executable and use the matching `hilda` or `serena` ID:

```powershell
$env:TYPEWRITER_LEGACY_MACHINE = 'hilda'
$env:TYPEWRITER_LEGACY_MODE = 'capture'
$env:APPDATA = Join-Path $env:TEMP ('typewriter-legacy-' + [guid]::NewGuid())
New-Item -ItemType Directory $env:APPDATA | Out-Null
& $godot --headless --main-pack $releaseExe --script (Resolve-Path ./Baseline/Legacy/published_session.gd).Path --quit-after 600
```

In the temporary profile, `Godiva Writing Room/current.hilda` or `current.serena` contains the captured session. The `LEGACY_SNAPSHOT` line contains the expected snapshot JSON. Capturing again may change session metadata such as generated page IDs and timestamps. The snapshot compares the page content and restored machine state independently of those values.
