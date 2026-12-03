"""Rebuild Serena's impression atlas from the owner photograph using Pillow."""

import sys
from statistics import median
from io import BytesIO
from urllib.request import urlopen
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter, ImageOps


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "References/Serena/Originals/20260519_190737.jpg"
DEST = ROOT / "GodivaStudio/machines/serena"
SOURCE_SHA256 = "319670737f80ea3855e34d5e1801bcae6bd467f9557e7e8901fa6262011f27e0"
CELL = (32, 52)
BASELINE = 36
COLUMNS = 10

# Calibrated from print on the curved sheet. At the top, the camera sees
# less of the letter's height relative to its width than at the number row.
# Each tuple gives the photographed character advance and the scale from
# an atlas pixel to a source pixel vertically.
ROW_SCALE = ((11.10, 0.372), (11.00, 0.396), (11.20, 0.416), (11.35, 0.459))

# Sample row, character centre x and baseline y in the EXIF-oriented photo.
# The baseline passes across the body of a descender, above its lowest ink.
SAMPLES = {
    "a": (0, 390.8, 344),
    "b": (0, 659.0, 349),
    "c": (0, 790.7, 352),
    "d": (0, 845.7, 353),
    "e": (0, 213.6, 344),
    "g": (0, 268.3, 344),
    "h": (0, 346.0, 344),
    "i": (0, 246.3, 344),
    "k": (0, 952.9, 356),
    "l": (1, 968.8, 385.4),
    "m": (1, 803.6, 382),
    "n": (0, 435.7, 344),
    "o": (0, 290.7, 344),
    "r": (0, 401.8, 344),
    "s": (0, 224.3, 344),
    "t": (0, 235.2, 344),
    "u": (0, 301.8, 344),
    "w": (2, 852.1, 446),
    "y": (1, 979.7, 385.4),
    "C": (2, 647.5, 445),
    "D": (1, 648.2, 380),
    "I": (1, 692.9, 381),
    "M": (0, 379.5, 344),
    "S": (0, 491.9, 345),
    "T": (0, 202.5, 344),
    "0": (3, 1244.0, 622),
    "1": (3, 1142.0, 622),
    "2": (3, 1153.5, 622),
    "3": (3, 1164.9, 622),
    "4": (3, 1176.2, 622),
    "5": (3, 1187.6, 622),
    "6": (3, 1198.9, 622),
    "7": (3, 1210.3, 622),
    "8": (3, 1221.6, 622),
    "9": (3, 1233.0, 622),
    ".": (0, 558.7, 346),
    "?": (1, 1052.5, 389),
}


def optical_cell(density, row, x, baseline, glyph, shear=0):
    pitch, y_scale = ROW_SCALE[row]
    box = (
        x - pitch / 2,
        baseline - BASELINE * y_scale,
        x + pitch / 2,
        baseline + (CELL[1] - BASELINE) * y_scale,
    )
    if shear:
        # Inverse-map each rectified atlas pixel directly into the photograph.
        # Pivot near the middle of the printed body to keep wide serifs in-cell.
        x_scale = pitch / CELL[0]
        skew = x_scale * shear
        cell = density.transform(CELL, Image.Transform.AFFINE,
            (x_scale, skew, box[0] - 22 * skew, 0, y_scale, box[1]),
            Image.Resampling.BICUBIC)
    else:
        cell = density.transform(CELL, Image.Transform.EXTENT, box, Image.Resampling.BICUBIC)
    return isolate_ink(cell, 2 if glyph in "i?" else 1)


def isolate_ink(cell, component_count):
    """Suppress paper speckle and neighboring serifs around the selected strike."""
    pixels = cell.load()
    width, height = CELL
    unvisited = {(x, y) for y in range(height) for x in range(width) if pixels[x, y] >= 38}
    components = []
    while unvisited:
        stack = [unvisited.pop()]
        component = []
        while stack:
            x, y = stack.pop()
            component.append((x, y))
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    neighbor = x + dx, y + dy
                    if neighbor in unvisited:
                        unvisited.remove(neighbor)
                        stack.append(neighbor)
        components.append(component)

    def weight(component):
        return sum(pixels[x, y] * (1 - 0.9 * abs(x - width / 2) / (width / 2))
                   for x, y in component)

    components.sort(key=weight, reverse=True)
    mask = Image.new("L", CELL)
    mask_pixels = mask.load()
    for component in components[:component_count]:
        for x, y in component:
            mask_pixels[x, y] = 255
    return ImageChops.multiply(cell, mask.filter(ImageFilter.MaxFilter(5)))


REFERENCE_URL = "https://www.selectric.org/selectric/fonts/prestigeelite.gif"
REFERENCE_SHA256 = "33ccf12491592765a36cd4af41e38a314647830413771ecbcf0df29e6d9bc795"


def prestige_cells(reference):
    """Register the IBM sample's rows to the measured 12-pitch strike cells."""
    ink = ImageOps.invert(reference.convert("L"))
    result = {}

    def place(glyph, box, baseline):
        tile = ink.crop(box)
        left, top, right, bottom = tile.getbbox()
        result[glyph] = (tile.crop((left, top, right, bottom)), box[1] + top - baseline)

    # Boundaries follow the actual outlines, including overlapping advance
    # widths on M, W and the diagonals. Observed Serena glyphs take priority.
    upper_edges = [20,74,124,172,224,275,326,375,428,477,526,578,626,
                   680,731,782,832,882,935,982,1032,1082,1133,1185,1235,1285,1336]
    lower_edges = [20,72,123,174,226,278,328,377,429,479,531,581,627,
                   680,731,783,836,885,936,986,1036,1084,1136,1188,1237,1287,1336]
    for chars, edges, ymin, ymax, base in (
        ("ABCDEFGHIJKLMNOPQRSTUVWXYZ", upper_edges, 36, 115, 100),
        ("abcdefghijklmnopqrstuvwxyz", lower_edges, 135, 219, 199),
    ):
        for index, glyph in enumerate(chars):
            place(glyph, (edges[index], ymin, edges[index+1], ymax), base-round(index*.12))

    # Punctuation appears in two rows and alternate layouts on the same scan.
    for chars, edges, ymin, ymax, base in (
        ("@#$%¢&*()", [70,125,178,226,277,325,376,428,480,521], 328,426,397),
        ("_", [520,590],405,426,397),
        ("+", [575,638],328,402,397),
        (':",', [686,730,788,834],328,426,397),
        (".?", [835,885,939],328,426,397),
        ("234567890", [70,121,172,223,274,325,376,427,478,529],428,518,497),
        ("-=", [527,582,635],428,518,497),
        (";'", [684,738,783],428,518,497),
        ("/", [885,937],428,518,497),
        ("!", [408,459],710,796,782),
        ("¼", [1130,1202],610,700,691),
        ("½", [1130,1202],711,800,792),
    ):
        for i, glyph in enumerate(chars):
            place(glyph, (edges[i], ymin, edges[i+1], ymax), base)
    return result


# Structural neighbors on the same element. Each group supplies comparable
# strokes, counters or terminals. Fractions use digits with diagonal strokes.
DONORS = (
    ("ABEFHKLNPQRUVWXZJGOY", "CDIMST"),
    ("ABPR", "DM"), ("EFHL", "IT"), ("GOQ", "CDS"),
    ("KNVWXYZ", "MT"), ("JU", "CDI"),
    ("fj", "itly"), ("pq", "gbd"), ("vxz", "wkyn"),
    ("@#$%¢&", "SgD8"), ("¼½", "247"),
    ("()/", "C7"), ("*_+-=", "Tt4"), ("""':;,\"!""", ".?i"),
)


def donor_chars(glyph, observed):
    for targets, neighbors in reversed(DONORS):
        if glyph in targets:
            return [c for c in neighbors if c in observed and c != glyph]
    if glyph.isupper():
        pool = "CDIMST"
    elif glyph.islower():
        pool = "abcdefghiklmnorstuwy"
    elif glyph.isdigit():
        pool = "023456789"
    else:
        pool = ".?i"
    return [c for c in pool if c in observed and c != glyph]


def outline(box, x_scale, y_scale, x_offset, y_offset):
    tile, top = box
    width = max(1, min(CELL[0], round(tile.width * x_scale)))
    height = max(1, round(tile.height * y_scale))
    stamp = tile.resize((width, height), Image.Resampling.LANCZOS)
    cell = Image.new("L", CELL)
    x = max(0, min(CELL[0] - width, round((CELL[0] - width) / 2 + x_offset)))
    y = max(0, min(CELL[1] - height, round(BASELINE + top * y_scale + y_offset)))
    cell.paste(stamp, (x, y))
    return cell


def ink_bounds(tile):
    return tile.point(lambda p: 255 if p >= 120 else 0).getbbox()


# Non-serif portions of individual upright stems, measured in registered
# cells. The two x centers identify the photo and reference strokes. Slanted
# diagonals, the junction of k and its arms, and damaged M are excluded.
STEMS = {
    "T": (17, 15.5, 17, 32), "h": (9.5, 7, 9, 29),
    "b": (8.5, 8.5, 9, 30), "d": (23, 22.5, 9, 29),
    "k": (7.5, 7, 9, 20), "D": (8.5, 8.5, 10, 28),
    "I": (16, 15.5, 10, 28), "l": (14, 16, 10, 31),
}


def stem_slope(tile, center, start, stop):
    points = []
    for y in range(start, stop + 1):
        xs = range(round(center) - 5, round(center) + 6)
        weights = [max(0, tile.getpixel((x, y)) - 64) for x in xs]
        if sum(weights):
            points.append((y, sum(x*w for x,w in zip(xs, weights)) / sum(weights)))
    return median((x1-x0)/(y1-y0) for y0,x0 in points for y1,x1 in points if y1-y0 >= 5)


def sheet_shears(observed, reference):
    anchors = []
    for c, (photo_x, ref_x, start, stop) in STEMS.items():
        scan = outline(reference[c], .63, .55, 0, 0)
        slope = stem_slope(observed[c], photo_x, start, stop) - stem_slope(scan, ref_x, start, stop)
        anchors.append((SAMPLES[c][1], slope))
    # A curved, obliquely photographed sheet makes stems converge. Row 0
    # and the next line share the same vanishing point within measurement
    # noise. Use spatially separated pairs for a robust horizontal gradient.
    gradient = median((b-a)/(xb-xa) for xa,a in anchors for xb,b in anchors if xb-xa > 150)
    intercept = median(slope-gradient*x for x,slope in anchors)
    # The lower numeric line is on a flatter part of the sheet. Its numeral
    # one supplies a straight, uninterrupted upright. The intermediate line
    # lies one third of the vertical distance from the text to the numerals.
    numeric = stem_slope(observed["1"], 16, 13, 30)
    fraction = numeric / (gradient*SAMPLES["1"][1]+intercept)
    factors = (1.0, 1.0, (2+fraction)/3, fraction)
    return {c: round((gradient*x + intercept)*factors[row], 4)
            for c,(row,x,_) in SAMPLES.items()}


def fit_geometry(reference, observed):
    measurements = {}
    for c, tile in observed.items():
        if c not in reference:
            continue
        left, top, right, bottom = ink_bounds(tile)
        stamp, ref_top = reference[c]
        sx = (right - left) / stamp.width
        sy = (bottom - top) / stamp.height
        measurements[c] = (sx, sy, (right + left - CELL[0]) / 2,
                           top - BASELINE - ref_top * sy)
    return measurements


def geometry_for(glyph, measurements):
    donors = donor_chars(glyph, measurements)
    # Use the element-wide registration for most of the geometry. Very small
    # dots have an unstable scale estimate, especially along the sheet curve.
    common = [m for c, m in measurements.items() if c.isalnum() and c != glyph]
    local = [measurements[c] for c in donors]
    return tuple(.65 * median(col) + .35 * median(detail)
                 for col, detail in zip(zip(*common), zip(*local)))


def impression(cell, radius, gain, offset):
    blurred = cell.filter(ImageFilter.GaussianBlur(radius))
    return blurred.point(lambda value: max(0, min(255, round(value * gain - offset))))


def coverage(tile):
    hist = tile.histogram()
    return [sum(hist[level:]) for level in (24, 64, 120, 184, 236)]


def strike_texture(cell, glyph, donor):
    # The photograph resolves only about eleven horizontal samples per
    # advance. Use a related actual strike as a displacement field. Separate
    # its softer pressure variations from small holes inside inked strokes.
    box = ink_bounds(donor)
    sample = donor.crop(box)
    pressure = sample.filter(ImageFilter.GaussianBlur(1.5))
    closed = sample.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))
    skips = ImageChops.subtract(closed, sample).filter(ImageFilter.GaussianBlur(.65))
    px, py = sample.size
    phase = ord(glyph)
    displacement = 0 if glyph == "_" else .35 if glyph in "-/=+¼½" else 1.0

    def reflect(value, size):
        remainder = value % (2 * size)
        return min(remainder, 2 * size - 1 - remainder)

    # Bilinear sampling extends edge values at the monospaced cell boundary.
    image = cell.load()
    result = Image.new("L", CELL)
    out = result.load()
    for y in range(CELL[1]):
        for x in range(CELL[0]):
            u, v = reflect(x + phase, px), reflect(y + phase // 3, py)
            dx = (pressure.getpixel((u, v)) - 120) / 115
            dy = (pressure.getpixel((reflect(x + phase + px // 2, px), reflect(y + phase // 3 + py // 2, py))) - 120) / 125
            xx = min(CELL[0]-1, max(0, x+dx*displacement))
            yy = min(CELL[1]-1, max(0, y+dy*displacement))
            i, j = int(xx), int(yy)
            k, l = min(i+1, CELL[0]-1), min(j+1, CELL[1]-1)
            fx, fy = xx-i, yy-j
            value = ((1-fy) * ((1-fx)*image[i,j] + fx*image[k,j])
                     + fy * ((1-fx)*image[i,l] + fx*image[k,l]))
            out[x,y] = round(value * (1 - .42 * skips.getpixel((u,v)) / 255))
    return result


def matched_cells(reference, observed, required):
    measurements = fit_geometry(reference, observed)
    optics = {}
    for c in measurements:
        cell = outline(reference[c], *geometry_for(c, measurements))
        target = coverage(observed[c])
        # The source photograph resolves about one pixel per three atlas
        # pixels. Match light skirts and dense cores independently by fitting
        # the area above five ink-density levels, including near saturation.
        best = float("inf")
        for radius in (.9, 1.25, 1.6, 2.0):
            for gain in (1.3, 1.6, 1.9, 2.2, 2.5):
                for offset in (8, 20, 32):
                    model = coverage(impression(cell, radius, gain, offset))
                    score = sum(((a-b) / max(target[2], 1)) ** 2
                                for a, b in zip(model, target))
                    if score < best:
                        best, optics[c] = score, (radius, gain, offset)

    result = {}
    for c in required:
        cell = outline(reference[c], *geometry_for(c, measurements))
        donors = donor_chars(c, optics)
        profile = [median(column) for column in zip(*(optics[d] for d in donors))]
        # Favor the larger donor impressions for a representative patch.
        texture_donors = [d for d in donors if d not in ".i"] or donors
        donor = observed[texture_donors[ord(c) % len(texture_donors)]]
        result[c] = strike_texture(impression(cell, *profile), c, donor)
    return result


def main():
    if hashlib.sha256(SOURCE.read_bytes()).hexdigest() != SOURCE_SHA256:
        raise ValueError("Source specimen differs from the registered photograph")
    with Image.open(SOURCE) as photo:
        page = ImageOps.exif_transpose(photo).convert("L")

    # Fill the narrow dark strokes to estimate the local unprinted paper.
    # Subtract the textured stock and retain grayscale edge/ink coverage.
    stock = page.filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.MinFilter(7))
    stock = stock.filter(ImageFilter.GaussianBlur(2))
    density = ImageChops.subtract(stock, page).point(
        lambda v: max(0, min(255, round((v - 23) * 2.25))),
    )
    # Supply a local reference GIF for an offline rebuild, or fetch the
    # identified period scan. Verify identical bytes in both cases.
    reference_bytes = Path(sys.argv[1]).read_bytes() if len(sys.argv) > 1 else urlopen(REFERENCE_URL, timeout=20).read()
    if hashlib.sha256(reference_bytes).hexdigest() != REFERENCE_SHA256:
        raise ValueError("Unexpected IBM reference scan")
    with Image.open(BytesIO(reference_bytes)) as reference:
        outlines = prestige_cells(reference)
    selection = json.loads((DEST / "selection.json").read_text(encoding="utf-8"))
    required = {face["glyph"] for pair in selection["keys"].values() for face in pair}
    missing = sorted(required - SAMPLES.keys())
    observed = {c: optical_cell(density, *sample, c) for c, sample in SAMPLES.items()}
    shears = sheet_shears(observed, outlines)
    # Leave subpixel deviations smaller than about half a pixel over the
    # cap height alone. These are below reliable resolution in this photo.
    applied = {c: shear if abs(shear) >= .025 else 0 for c,shear in shears.items()}
    observed = {c: optical_cell(density, *SAMPLES[c], c, shear) if shear else observed[c]
                for c, shear in applied.items()}
    inferred = matched_cells(outlines, observed, missing)
    rows = (len(required) + COLUMNS - 1) // COLUMNS
    alpha = Image.new("L", (COLUMNS * CELL[0], rows * CELL[1]))
    glyphs, inferred_glyphs = {}, {}
    for index, glyph in enumerate([*SAMPLES, *missing]):
        x = index % COLUMNS * CELL[0]
        y = index // COLUMNS * CELL[1]
        if glyph in SAMPLES:
            tile = observed[glyph]
            glyphs[glyph] = [x, y, *CELL]
        else:
            tile = inferred[glyph]
            inferred_glyphs[glyph] = [x, y, *CELL]
        alpha.paste(tile, (x, y))

    atlas = Image.new("RGBA", alpha.size, (36, 36, 32, 0))
    atlas.putalpha(alpha)
    DEST.mkdir(parents=True, exist_ok=True)
    atlas.save(DEST / "specimen.png")
    metadata = {
        "source": SOURCE.relative_to(ROOT).as_posix(),
        "source_sha256": SOURCE_SHA256,
        "inferred_source": REFERENCE_URL,
        "inferred_source_sha256": REFERENCE_SHA256,
        "inferred_method": "IBM Prestige Elite scan outlines registered to Serena’s photographed strikes, with geometry and grayscale edge coverage fitted from related observed faces.",
        "observed_deskew_dx_per_dy": applied,
        "cell_size": list(CELL),
        "baseline": BASELINE,
        "specimen_pitch_cpi": 12,
        "glyphs": glyphs,
        "inferred_glyphs": inferred_glyphs,
        "chars": {glyph: rect[:2] for glyph, rect in glyphs.items()},
    }
    (DEST / "specimen.json").write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
