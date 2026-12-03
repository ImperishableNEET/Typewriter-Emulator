"""Rectify two face photographs of the Correcting Selectric II jewel.

Pass the 1600-pixel listing photos referenced in References/Serena/README.md,
beige then black, followed by the eight-bar IBM SVG. The exported outline contains only the plate lettering.
Requires OpenCV, NumPy and PyMuPDF only to regenerate the outlines.
"""
import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import pymupdf
import cv2
import numpy as np

SIZE = 600
# Physical corners in each original photo. Order is TL, TR, BR, BL.
VIEWS = [
    ((720, 492, 250, 239), [(32,59),(434,39),(467,459),(49,480)]),
    ((528, 566, 309, 319), [(36,31),(468,39),(475,452),(32,446)]),
]
planes = []
for filename, (crop, corners) in zip(sys.argv[1:3], VIEWS):
    image = cv2.imread(filename, cv2.IMREAD_GRAYSCALE)
    x, y, w, h = crop
    points = np.float32(corners) * np.float32([w,h]) / 520 + [x,y]
    transform = cv2.getPerspectiveTransform(points.astype(np.float32),
        np.float32([(0,0),(SIZE,0),(SIZE,SIZE),(0,SIZE)]))
    gray = cv2.warpPerspective(image, transform, (SIZE,SIZE), flags=cv2.INTER_CUBIC)
    planes.append(gray)

# The second jewel is square-on and resolves the small counters clearly.
# Use the other sample as a visual cross-check; its print weight differs.
gray = planes[1]
rows = [(45,300),(310,413),(416,528)]
groups = []
for top, bottom in rows:
    band = gray[top:bottom,40:565]
    _, mask = cv2.threshold(band,0,255,cv2.THRESH_BINARY_INV + cv2.THRESH_OTSU)
    contours, hierarchy = cv2.findContours(mask, cv2.RETR_TREE, cv2.CHAIN_APPROX_SIMPLE)
    paths = []
    for c in contours:
        if abs(cv2.contourArea(c)) < 11:
            continue
        c = cv2.approxPolyDP(c, .95, True).reshape(-1,2)
        paths.append([[round((float(px)+40)/SIZE,5),round((float(py)+top)/SIZE,5)] for px,py in c])
    groups.append(paths)
# Use the vector master for the stripes. The physical jewel establishes the
# bounding box and the two text lines below it. Keep all eight bars parallel.
root = ET.parse(sys.argv[3]).getroot()
# The comparison jewels carry the three initials alone.
for group in root.iter():
    for child in list(group):
        if child.get("id") == "Registered":
            group.remove(child)
svg = pymupdf.open(stream=ET.tostring(root), filetype="svg")
pix = svg[0].get_pixmap(matrix=pymupdf.Matrix(3, 3), alpha=True)
alpha = np.frombuffer(pix.samples,np.uint8).reshape(pix.height,pix.width,pix.n)[:,:,-1]
occupied = np.where(np.max(alpha, axis=0) > 128)[0]
alpha = alpha[:,occupied[0]:occupied[-1]+1]
contours,_ = cv2.findContours((alpha > 128).astype(np.uint8),cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_SIMPLE)
groups[0] = []
for c in contours:
    points = cv2.approxPolyDP(c, .9, True).reshape(-1,2)
    groups[0].append([[round(.092 + float(x)/alpha.shape[1]*.832,5),
                       round(.138 + float(y)/pix.height*.322,5)] for x,y in points])
Path(__file__).with_name("maker-jewel.json").write_text(json.dumps(groups,separators=(",",":"))+"\n")
