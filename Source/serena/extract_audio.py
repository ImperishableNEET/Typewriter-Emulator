"""Cut the CC0 Correcting Selectric II field recording for Serena.

Obtain https://cdn.freesound.org/previews/224/224012_82274-hq.mp3 (SHA256
07a7b323775cc6dd85b66282913afec9291afa6b0af4b1c8174b11f1809e857d).
Decode with ffmpeg -i source.mp3 -ar 24000 -ac 1 -c:a pcm_s16le source.wav
then run python Source/serena/extract_audio.py source.wav (NumPy, SciPy).
"""
import argparse
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfiltfilt

OUTPUT = Path(__file__).resolve().parents[2] / "GodivaStudio/machines/serena/audio"
# Peaks of isolated attacks in the paragraph. Skip the earlier key-lever
# click: the simulator already produces that independently at the keyboard.
CONTACTS = [40.594, 43.064, 45.482, 50.890, 56.182, 57.042,
            59.908, 73.242, 75.544, 81.242, 87.622, 89.282]
PAPER = {
    "paper_in": [(1.51, 1.92), (3.73, 3.97), (8.27, 8.68)],
    "paper_out": [(109.52, 109.86), (111.10, 111.45), (112.60, 112.98)],
}
# Consecutive print contacts shift from the far to the near margin across
# these operations in the stereo original. Each tuple is onset / split / end.
RETURNS = [(31.043, 31.135, 31.292), (48.224, 48.323, 48.469),
           (64.589, 64.680, 64.831), (85.274, 85.365, 85.524)]


def extract(path, returns_only=False):
    rate, pcm = wavfile.read(path)
    if pcm.ndim != 1 or pcm.dtype != np.int16 or rate != 24000:
        raise ValueError("Expected mono 24 kHz PCM16")
    clean = sosfiltfilt(butter(2, 75, fs=rate, btype="highpass", output="sos"), pcm / 32768)
    OUTPUT.mkdir(exist_ok=True)
    def segment(start, end):
        return clean[round(start * rate):round(end * rate)].copy()
    def write(name, data, peak, level=None):
        gain = peak / np.max(np.abs(data))
        if level:
            gain = min(gain, level / np.sqrt(np.mean(data[:round(.024 * rate)] ** 2)))
        wavfile.write(OUTPUT / (name + ".wav"), rate, np.round(data * (32767 * gain)).astype(np.int16))
    def fade(data, attack, release):
        a, r = round(rate * attack), round(rate * release)
        data[:a] *= np.linspace(0, 1, a)
        data[-r:] *= np.linspace(1, 0, r) ** 2
        return data
    for index, (start, split, end) in enumerate(RETURNS, 1):
        write(f"return_start_{index:02}", fade(segment(start, split), .002, .008), .70)
        write(f"return_stop_{index:02}", fade(segment(split, end), .006, .023), .74)
    if returns_only:
        return
    for index, peak in enumerate(CONTACTS, 1):
        take = fade(segment(peak - .011, peak + .061), .001, .013)
        write(f"print_{index:02}", take, .82, .155)
    for action, intervals in PAPER.items():
        for index, (start, end) in enumerate(intervals, 1):
            write(f"{action}_{index:02}", fade(segment(start, end), .012, .038), .48)
    # The motor is already running in this interval before the paragraph.
    # Overlap two ends of the same stationary recording for a continuous loop.
    bed = segment(14.78, 15.99)
    overlap = round(.13 * rate)
    ramp = np.linspace(0, np.pi / 2, overlap)
    loop = bed[:-overlap].copy()
    loop[:overlap] = bed[-overlap:] * np.cos(ramp) + bed[:overlap] * np.sin(ramp)
    write("motor", loop, .67)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("wav", type=Path)
    parser.add_argument("--returns-only", action="store_true")
    args = parser.parse_args()
    extract(args.wav, args.returns_only)
