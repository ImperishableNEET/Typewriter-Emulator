# Serena recording source

The 27 mono WAV files in `GodivaStudio/machines/serena/audio/` use a field recording by secretmojo of another IBM Correcting Selectric II, dedicated to the public domain under CC0 1.0. The recordist describes loading a sheet, typing paragraphs and rolling the sheet out. The bell on that particular machine was broken. [Original recording](https://freesound.org/people/secretmojo/sounds/224012/) · [CC0 dedication](https://creativecommons.org/publicdomain/zero/1.0/)

| Files | Source and treatment |
|---|---|
| `print_01` through `print_12` | Twelve different isolated strikes during the paragraphs. Each cut begins approximately 11 ms before the dominant contact peak. The keyboard trip has a separate emitter. |
| `motor` | A quiet running interval before the paragraph, high-pass filtered to reduce room rumble and crossfaded into a 1.08 s loop. It includes the machine's belt and room sound. Acceleration and coast follow Serena's simulated rotor. |
| `paper_in_01` through `03`, `paper_out_01` through `03` | Three short excerpts apiece from the opening paper-loading passage and the closing paper-removal passage. Each set comes from one sheet-handling operation. |

The extraction recipe records every cut time and the downloaded preview's SHA-256. Decode the preview once and run the recipe to reproduce the shipped files. The runtime keeps the recordings mono for spatial playback and shuffles the takes without consecutive duplicates. [Extraction script](extract_audio.py) · [Full mechanism coverage](../../docs/serena-sound-coverage.md)

## Selectric listening references

Two Phoenix Typewriter demonstrations show a working margin gong. The beige machine's front badge reads Selectric II. At 5:59–6:03 and 6:14–6:16 its repeated rings have dominant modes near 2,358, 5,926 and 10,490 Hz. On the blue repair machine, the rings around 3:54–4:00 have modes near 2,388, 6,087 and 10,826 Hz. The author identifies the second machine as a Selectric. The exact submodel of the blue one is uncertain. [Beige machine, repeated margin operation at 5:59](https://www.youtube.com/watch?v=rsSG0L0Ts2E&t=359s) · [Blue machine, bell repair at 3:54](https://www.youtube.com/watch?v=N2qoEWTT0qA&t=234s)

Serena's original gong synthesis uses modes at 2,373, 6,006 and 10,655 Hz. Short-time spectra of multiple rings established the frequencies. The lower two decay times are representative estimates from the videos. The weaker third mode and its decay are approximate. Four hammer responses vary the attack brightness and decay while preserving the pitch of this one gong. The video tracks stay outside the distributed bank. The distributed field-recorded WAVs use the CC0 donor.

| Source | What it can establish |
|---|---|
| [Phoenix Typewriter, correction demonstration at 1:02](https://www.youtube.com/watch?v=sKmVFYFL_Ks&t=62s) | The front badge and open carrier identify a blue Correcting Selectric II. The operator reaches the correction button around 1:05, then works the keyboard. This sequence gives the context for distinguishing a correction operation from an ordinary strike. |
| [Phoenix Typewriter, ribbon and lift-off tape installation](https://www.youtube.com/watch?v=BXBNMPc6rbg) | A model-specific visual and acoustic comparison for cassette and tape handling. |
| [Phoenix Typewriter, noisy shift clutch repair](https://www.youtube.com/watch?v=llmLuWLl-ds) | A fault comparison. An unhealthy clutch can produce its own noise during shift. |
| [Typewriter Chicago, speed typing](https://www.youtube.com/watch?v=mLqGwvoO35g) | Human operated Correcting Selectric II, useful for comparing the overlap of successive cycles. |
| [Alnwlsn, hour-long real-time Selectric II run](https://www.youtube.com/watch?v=dvlEfIUYEWk) | A modified, automatically driven mechanism recorded by phone. Useful for repeated machine rhythm and carrier travel; the actuator adds its own noise. |
| [ADC Theatre sound-effects catalogue, track 4-33](https://www.adctheatre.com/media/3010/adcsoundeffects.pdf#page=8) | Independent 1:40 library recording catalogued as power-on, load, type, remove. The catalogue establishes the source and its contents; no recording was auditioned or incorporated from this listing. |

No additional operation-labelled CC0 recording was verified for Space, Backspace or either direction of Shift. Four Returns were identified from the existing stereo donor as described below. Keyslam's pack derives from the same secretmojo recording and its bell is from an unidentified antique typewriter. Tomlija's field recording identifies only an old IBM electric machine and a commenter disputes that identification. [Keyslam provenance](https://keyslam.com/sounds/selectric/) · [Tomlija field recording](https://freesound.org/people/Tomlija/sounds/96925/)


## Powered Return and standalone Index

Four line-end events in the donor's original stereo preview have the same two-burst signature. Their identification as powered Returns is inferred from carrier travel. Across each preceding line, the stereo arrival delay of the print impacts progresses from roughly −0.75 to +1.9 samples at 24 kHz. Across each candidate, that delay resets to the starting side of the keyboard, then begins progressing again. The candidate sits between the last impact at one side and the first at the other. The donor describes typing paragraphs. The four selections are identified independently of the broken warning bell.

| Return | Recorded onset to split (s) | Recorded tail (s) |
| --- | --- | --- |
| 1 | 31.043–31.135 | 31.135–31.292 |
| 2 | 48.224–48.323 | 48.323–48.469 |
| 3 | 64.589–64.680 | 64.680–64.831 |
| 4 | 85.274–85.365 | 85.365–85.524 |

To reproduce the position check, decode the original MP3 to stereo 24 kHz PCM. Hann-window both channels over 480 samples with a 120-sample hop. Compute the cross-power spectrum, divide each bin by its magnitude, retain bins 16–154, and take the inverse transform at 8× length. Track the peak within ±10 input samples over loud print transients. The source has sufficient channel separation for successive line resets; the delay is a relative location cue, not a calibrated carrier distance.

The emulator shuffles the four attacks and four tails without immediate repeats. The attack follows the engagement of the return drive. A quiet modeled travel loop follows the carrier over the actual simulated distance. The tail follows arrival at the left margin. The separately synthesized Index sound is suppressed during a recorded Return, since each source operation already included paper feed. Short returns use the same endpoints with less travel between them; these donor excerpts do not establish separate stop acoustics for short returns. A standalone Index and a Return at the margin both retain a local modeled paper-feed sound. The stereo trace cannot establish that a stationary action was specifically an Index keypress.

Phoenix Typewriter's repair video identifies the three operational latches around 1:43–1:52. After adjustment, the visible carrier moves rapidly left around 8:37.7 and 8:43.5; the two events have different travel lengths. This is synchronization and comparison evidence. The teardown and fault recordings are excluded from the sound bank. A separate sound-effects catalogue lists isolated Selectric Return, but the exact Selectric generation is unspecified and the commercial library has its own license. [Repair demo, latch identification](https://www.youtube.com/watch?v=MXyeWVgtqDM&t=103s) · [Return comparison](https://www.youtube.com/watch?v=MXyeWVgtqDM&t=515s) · [GFX Sounds catalogue](https://gfxsounds.com/category/typewriter-sound-effects/) · [CC0 donor](https://freesound.org/people/secretmojo/sounds/224012/)

## Single Space and rotary Backspace

Phoenix Typewriter demonstrates a rotary backspace driver and ratchet. At 5:50–5:55 the carrier steps repeatedly while the technician applies a load by hand. These bursts are a useful listening comparison for a powered backspace. The open machine, changing load and nearby contacts make it difficult to assign individual peaks to the driver and the escapement pawl. A second repair records a machine that repeats Backspace unintentionally. Its repeating rhythm belongs to the fault. [Loaded rotary backspace trial](https://www.youtube.com/watch?v=7OoJDI3HNbQ&t=350s) · [Repeating backspace repair](https://www.youtube.com/watch?v=mZAQRFLRSrU)

In the Return/Index repair video, the technician identifies the Spacebar actuator at about 1:38. Space can trip the faulty adjacent mechanism before repair. Use the post-adjustment trial when comparing operation. IBM identifies several repeatable keys, so repeat cadence alone gives an ambiguous identification. In the CC0 stereo donor, print transients traverse roughly 2.65 samples of interchannel delay over a whole line. The one-eighth-sample analysis grid resolves the large jump of a Return but cannot reliably resolve individual one-column direction changes. Keyslam's “Space” and “Delete” bindings also reuse the same recording. Neither binding establishes the physical key in the source audio. [Spacebar actuator and adjacent latch](https://www.youtube.com/watch?v=MXyeWVgtqDM&t=98s) · [Post-adjustment trial](https://www.youtube.com/watch?v=MXyeWVgtqDM&t=495s) · [IBM operating instructions, repeat keys](https://vtda.org/docs/computing/IBM/Other/Typewriters/Selectric/1206423_SelectricIIOperating_1973.pdf#page=14) · [Keyslam source and assignments](https://keyslam.com/sounds/selectric/)

Both single-column sounds use four synthesized variants. Backspace and Correction place their shared contact at the fixed rotary ratchet as its driver engages. The simulated pitch control sets the engagement phase. Space places its escapement sound at the moving pawl as it seats. The finger sounds stay at the struck key. The comparison videos contributed no audio samples. A recording suitable for replacing these effects still needs a clearly identified action and reusable terms.

Richard Alan Hannon recorded a 1973 IBM Selectric II with stereo room microphones and contact microphones. His catalogue identifies a two-second fast Backspace passage and six seconds of individually spaced Backspaces, plus separate takes of Express Backspace. It also lists two continuous Spacebar runs and a four-second repeat loop. These offer a comparison for normal Backspace and typamatic Space. The library is sold under a royalty-free license. The public project's third-party sound bank uses CC0. [Recordist's session notes](https://www.evocativesound.com/2023/10/13/typewriters/) · [Track list](https://www.asoundeffect.com/wp-content/uploads/2023/09/Typewriters-sound-effects-library-by-Evocative-Sound-Visuals-Typewriters-tracklist.pdf) · [Library and license listing](https://www.asoundeffect.com/sound-library/typewriters-4/)
