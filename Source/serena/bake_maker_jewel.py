"""Bake the traced jewel artwork for the single printed metal face."""
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

directory = Path(__file__).resolve().parent
size = 2048
ink = Image.new("1", (size, size))
for group in json.loads((directory / "maker-jewel.json").read_text()):
    band = Image.new("1", ink.size)
    for contour in group:
        path = Image.new("1", ink.size)
        ImageDraw.Draw(path).polygon([(x * size, y * size) for x, y in contour], fill=1)
        band = ImageChops.logical_xor(band, path)
    ink = ImageChops.logical_or(ink, band)

mask = ink.convert("L").resize((1024, 1024), Image.Resampling.LANCZOS)
plate = Image.new("RGB", mask.size, (210, 209, 202))
plate.paste((54, 50, 46), mask=mask)
plate.save(directory / "maker-jewel.png", optimize=True)
