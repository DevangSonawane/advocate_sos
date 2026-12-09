"""Keys the Advo360 monogram off its black background into a transparent PNG.
    python3 tool/extract_monogram.py <monogram-on-black.png|webp>
Writes assets/images/monogram.png.
"""
import sys
from PIL import Image, ImageChops

src = Image.open(sys.argv[1]).convert('RGB')
r, g, b = src.split()
peak = ImageChops.lighter(ImageChops.lighter(r, g), b)  # brightest channel


def a_of(v):  # black -> clear, anything lit -> solid, smooth in between
    t = max(0.0, min(1.0, (v - 4) / 60))
    return round(255 * t * t * (3 - 2 * t))


alpha = peak.point(a_of)
# Un-blend the black from soft edges so they keep their gold, not a dark rim.
px, ap = src.load(), alpha.load()
out = Image.new('RGBA', src.size)
op = out.load()
for j in range(src.size[1]):
    for i in range(src.size[0]):
        a = ap[i, j]
        if a == 0:
            op[i, j] = (0, 0, 0, 0)
            continue
        f = a / 255
        op[i, j] = (*(min(255, round(c / f)) for c in px[i, j]), a)
bx = alpha.point(lambda v: 255 if v > 8 else 0).getbbox()
out = out.crop((bx[0] - 10, bx[1] - 10, bx[2] + 10, bx[3] + 10))
out.save('assets/images/monogram.png', optimize=True)
print('monogram', out.size)
