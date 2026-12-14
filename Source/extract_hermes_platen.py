"""Extract one provisional platen take from the CC0 Freesound 519622 preview."""
from argparse import ArgumentParser
from hashlib import sha256
from pathlib import Path
import subprocess
import wave

import numpy as np

from build_sound_tempos import ROOT, retime


RATE = 48000
DONOR_HASH = "c3d835a25d4861c81b661586f2bcc8979d4971e984b0c830e9aea04f42916b71"


def extract(source: Path, start: float, stop: float):
    if sha256(source.read_bytes()).hexdigest() != DONOR_HASH:
        raise ValueError("Expected Freesound's original 519622 high-quality MP3 preview")
    if not 176.35 <= start < stop <= 179.53 or not .03 <= stop - start <= .05:
        raise ValueError("Expected a single short contact from the documented late passages")
    decoded = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(source), "-af", "highpass=f=65",
        "-ac", "1", "-ar", str(RATE), "-f", "s16le", "-"
    ])
    samples = np.frombuffer(decoded, "<i2")[round(start * RATE):round(stop * RATE)].astype(float)
    samples[:48] *= np.linspace(0, 1, 48)
    samples[-240:] *= np.linspace(1, 0, 240)
    peaks = []
    for path in sorted(ROOT.glob("platen*.wav")):
        if path.stem not in ("platen_mechanism", "platen_06"):
            with wave.open(str(path), "rb") as stream:
                peaks.append(abs(np.frombuffer(stream.readframes(stream.getnframes()), "<i2").astype(float)).max())
    samples *= np.median(peaks) / abs(samples).max()
    output = ROOT / "platen_06.wav"
    with wave.open(str(output), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", ""))
        stream.writeframes(np.rint(samples).astype("<i2").tobytes())
    for label, speed in (("quick", 1.16), ("deliberate", .84)):
        retime(output, speed, ROOT / "tempo" / f"platen_06_{label}.wav")


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("start", type=float)
    parser.add_argument("stop", type=float)
    args = parser.parse_args()
    extract(args.source, args.start, args.stop)
