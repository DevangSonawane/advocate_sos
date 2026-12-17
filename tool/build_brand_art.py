"""Builds the launcher icons (Android, iOS) and native splash art from
assets/images/monogram.png.  Run from the project root:
    python3 tool/build_brand_art.py
"""
import json, os
from PIL import Image, ImageChops, ImageDraw, ImageFilter

NAVY = (11, 31, 68)
GOLD = (212, 175, 55)
RES = 'android/app/src/main/res'
mono = Image.open('assets/images/monogram.png').convert('RGBA')


def fit(width):
    return mono.resize((width, round(mono.height * width / mono.width)), Image.LANCZOS)


def place(canvas, width, dy=0):
    m = fit(width)
    canvas.alpha_composite(m, ((canvas.width - m.width) // 2, (canvas.height - m.height) // 2 + dy))
    return canvas


def navy_tile(size):
    """Navy with a soft light from the top left and subtle center halo."""
    t = Image.new('RGBA', (size, size), (*NAVY, 255))
    glow = Image.new('L', (size, size), 0)
    ImageDraw.Draw(glow).ellipse((-size * 0.3, -size * 0.4, size * 0.75, size * 0.6), fill=110)
    glow = glow.filter(ImageFilter.GaussianBlur(size * 0.18))
    t.paste(Image.new('RGBA', (size, size), (34, 62, 118, 255)), (0, 0), glow)
    center = Image.new('L', (size, size), 0)
    ImageDraw.Draw(center).ellipse((size * 0.16, size * 0.16, size * 0.84, size * 0.84), fill=95)
    center = center.filter(ImageFilter.GaussianBlur(size * 0.12))
    t.paste(Image.new('RGBA', (size, size), (42, 74, 134, 255)), (0, 0), center)
    shade = Image.new('L', (size, size), 0)
    ImageDraw.Draw(shade).ellipse((size * 0.3, size * 0.45, size * 1.4, size * 1.5), fill=120)
    shade = shade.filter(ImageFilter.GaussianBlur(size * 0.2))
    t.paste(Image.new('RGBA', (size, size), (5, 15, 38, 255)), (0, 0), shade)
    return t


S = 1024
# Full icon (iOS, legacy Android): navy tile, gold rounded rim, emblem.
full = navy_tile(S)
rim = Image.new('RGBA', (S * 2, S * 2), (0, 0, 0, 0))
ImageDraw.Draw(rim).rounded_rectangle((112, 112, S * 2 - 112, S * 2 - 112), radius=380, outline=(*GOLD, 255), width=26)
full.alpha_composite(rim.resize((S, S), Image.LANCZOS))
place(full, 760, 0)

# Adaptive icon: art inside the 66dp safe zone of the 108dp canvas.
fg = place(Image.new('RGBA', (432, 432), (0, 0, 0, 0)), 256, 0)
bg = navy_tile(432)
# Themed icons use only alpha, so clear the light field or it becomes a blob.
dark = fg.convert('L').point(lambda v: max(0, min(255, (225 - v) * 5)))
themed = Image.new('RGBA', fg.size, (255, 255, 255, 0))
themed.putalpha(ImageChops.multiply(fg.getchannel('A'), dark))
for d, s in {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}.items():
    out = f'{RES}/mipmap-{d}'
    a = round(108 * s)
    fg.resize((a, a), Image.LANCZOS).save(f'{out}/ic_launcher_foreground.png')
    themed.resize((a, a), Image.LANCZOS).save(f'{out}/ic_launcher_monochrome.png')
    bg.resize((a, a), Image.LANCZOS).save(f'{out}/ic_launcher_background.png')
    full.resize((round(48 * s),) * 2, Image.LANCZOS).save(f'{out}/ic_launcher.png')

# Native splash: monogram 150dp wide (600px at 4x). Android 12+ icon canvas is
# 288dp (1152px); older Android centres splash_logo on the navy.
place(Image.new('RGBA', (1152, 1152), (0, 0, 0, 0)), 600).save(f'{RES}/drawable-nodpi/splash_icon.png')
fit(600).save(f'{RES}/drawable-xxxhdpi/splash_logo.png')

# iOS launch screen: the same 150pt emblem on navy.
for n, s in {'': 1, '@2x': 2, '@3x': 3}.items():
    fit(150 * s).save(f'ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage{n}.png')

ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
rgb = full.convert('RGB')  # App Store icons must have no alpha
for e in json.load(open(f'{ios}/Contents.json'))['images']:
    if 'filename' in e:
        px = round(float(e['size'].split('x')[0]) * int(e['scale'][0]))
        rgb.resize((px, px), Image.LANCZOS).save(f"{ios}/{e['filename']}")
full.save('build/icon_preview.png') if os.path.isdir('build') else None
print('brand art built')
