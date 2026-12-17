"""Cuts the Advocate 360 emblem out of the client's logo sheet.

    python3 tool/extract_monogram.py [logo_sheet.jpg]
    python3 tool/build_brand_art.py   # then refresh icons and splash

Only the sheet *around* the emblem is removed. The light field inside the ring
stays, because the figure's dark robe is unreadable on the app's navy without it.
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd

SHEET = sys.argv[1] if len(sys.argv) > 1 else 'tool/logo_sheet.jpg'
OUT = 'assets/images/monogram.png'
BOX = (122, 184, 743, 816)  # the emblem on the 864x1152 sheet, without the wordmark
UP = 2

src = Image.open(SHEET).convert('RGB').crop(BOX)
img = np.asarray(src.resize((src.width * UP, src.height * UP), Image.BICUBIC)).astype(float)
h, w, _ = img.shape

# The sheet is a soft gradient: fit a plane per channel to its clean pixels.
yy, xx = np.mgrid[0:h, 0:w]
A = np.stack([np.ones(h * w), xx.ravel() / w, yy.ravel() / h], 1)
clean = ((img.min(2) > 225) & (np.ptp(img, axis=2) < 12)).ravel()
bg = (A @ np.linalg.lstsq(A[clean], img.reshape(-1, 3)[clean], rcond=None)[0]).reshape(h, w, 3)

# Sheet = near-background pixels reachable from the corner.
# Ink is always darker than the sheet; lighter pixels are only JPEG ringing.
diff = np.maximum(bg - img, 0).max(2)
labels, _ = nd.label(diff < 22)
outside = labels == labels[0, 0]

# Un-mix the soft edge: pixel = a * ink + (1 - a) * sheet, taking the ink colour
# from the strongest pixel nearby.
R = 4 * UP // 2
best, ink = np.full((h, w), -1.0), np.zeros_like(img)
for dy in range(-R, R + 1):
    for dx in range(-R, R + 1):
        if dx * dx + dy * dy > R * R:
            continue
        d = np.roll(diff, (dy, dx), (0, 1))
        m = d > best
        best[m] = d[m]
        ink[m] = np.roll(img, (dy, dx), (0, 1))[m]
v = ink - bg
a = np.clip(((img - bg) * v).sum(2) / np.maximum((v * v).sum(2), 1), 0, 1)
a = np.clip((a - 0.16) / 0.72, 0, 1)
a[best < 70] = 0  # no real ink nearby: compression noise
edge = nd.binary_dilation(outside, iterations=2 * UP)
edge |= nd.binary_dilation(outside, iterations=6 * UP) & (diff < 60)  # slivers in tight corners
alpha = np.where(edge, a, 1.0)
alpha[nd.distance_transform_edt(outside) > 2 * UP] = 0

# Drop islands too small to be artwork.
parts, n = nd.label(alpha > 0.02)
sizes = nd.sum(alpha > 0.5, parts, range(n + 1))
alpha[sizes[parts] < 150] = 0

rgb = np.where((edge & (alpha < 0.999))[..., None], ink, img)
out = Image.fromarray(np.dstack([rgb, alpha * 255]).round().clip(0, 255).astype('uint8'), 'RGBA')
out = out.crop(out.getchannel('A').point(lambda p: 255 if p > 40 else 0).getbbox())
out = out.resize((900, round(900 * out.height / out.width)), Image.LANCZOS)  # 3x its largest on-screen size
out.save(OUT, optimize=True)
print(OUT, out.size)
