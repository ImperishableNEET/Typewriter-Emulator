"""Build Godiva's pitch-preserving rebound and carriage tempo variations."""
from pathlib import Path
import re
import subprocess
import wave

import numpy as np

ROOT = Path(__file__).resolve().parents[1] / "GodivaStudio/assets/sounds"
PATTERN = re.compile(r"(?:strike_\d+|(?:shift_(?:press|release)|space|return(?:_short)?|backspace|platen)(?:_\d+)?|(?:jam|miss|tab)(?:_\d+|_mechanism))$")


def retime(source, speed, output):
    with wave.open(str(source), "rb") as stream:
        channels = stream.getnchannels()
        rate = stream.getframerate()
        assert stream.getsampwidth() == 2
        samples = np.frombuffer(stream.readframes(stream.getnframes()), "<i2").reshape(-1, channels)
    # Keep contact at sample zero. Stretch the rest with linked stereo channels
    # and padding so the transform can resolve the last transient.
    command = ["ffmpeg", "-v", "error", "-i", str(source), "-af",
               f"apad=pad_dur=0.18,rubberband=tempo={speed}:pitch=1:transients=crisp:channels=together",
               "-f", "s16le", "-"]
    result = np.frombuffer(subprocess.check_output(command), "<i2").reshape(-1, channels)
    result = result[:round(len(samples) / speed)].astype(float)
    attack = min(round(rate * .015), len(result) // 4, len(samples) // 4)
    mix = np.linspace(0, 1, attack)[:, None] ** 2
    result[:attack] = samples[:attack] * (1 - mix) + result[:attack] * mix
    fade = min(len(result), round(rate * .006))
    result[-fade:] *= np.linspace(1, 0, fade)[:, None]
    with wave.open(str(output), "wb") as stream:
        stream.setparams((channels, 2, rate, 0, "NONE", ""))
        stream.writeframes(np.rint(result).clip(-32768, 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    folder = ROOT / "tempo"
    folder.mkdir(exist_ok=True)
    for source in sorted(ROOT.glob("*.wav")):
        if PATTERN.fullmatch(source.stem):
            for label, speed in (("quick", 1.16), ("deliberate", .84)):
                retime(source, speed, folder / f"{source.stem}_{label}.wav")
