"""Artwork beside the rear controls, registered to Serena photo 1000162730."""
from math import radians, sin
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

size = 1536
def srgb(linear):
    return round(255 * (1.055 * linear ** (1 / 2.4) - .055))

atlas = Image.new("RGB", (size, 2 * size), tuple(map(srgb, (.078, .145, .242))))
paint = ImageDraw.Draw(atlas)
ink = (50, 54, 54)
font = ImageFont.truetype("DejaVuSans.ttf", 70)

def pixel(x, y):
    left = x < 0
    return ((x + 24.7 if left else x - 19.7) / 5 * size,
            ((18.8-y) / 6.4 + (0 if left else 1)) * size)

for idx, mark in enumerate("ABCDE"):
    y = 14.5 + 3.77 * sin(radians(-14 + 7 * idx))
    paint.text(pixel(-21.05, y), mark, font=font, fill=ink, anchor="mm")
for y, value in ((13.65, "12"), (15.25, "10")):
    paint.text(pixel(-22.36, y), value, font=font, fill=ink, anchor="mm")
    x, v = pixel(-22.36, y+.32)
    paint.line([(x-22,v+18),(x,v-16),(x+22,v+18)], fill=ink, width=5)
# Single, half-step and double marks are dark on the owner's blue enamel.
for y, width in ((13.72,.31), (14.50,.15), (15.23,.31), (15.40,.31)):
    paint.line([pixel(21.17-width,y),pixel(21.17,y)],fill=ink,width=8)
atlas.resize((512,1024), Image.Resampling.LANCZOS).save(Path(__file__).with_name("rear-scales.png"))
