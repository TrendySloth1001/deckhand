"""Draws the app icon in every size. Needs Pillow: python3 tool/make_icon.py"""
import json, os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = 2048
TOP, BOTTOM = (143, 69, 255), (67, 9, 173)


def gradient():
    """From the top left to the bottom right."""
    small = Image.new('RGB', (256, 256))
    small.putdata([
        tuple(round(a + (b - a) * (x + y) / 510) for a, b in zip(TOP, BOTTOM))
        for y in range(256) for x in range(256)
    ])
    return small.resize((S, S), Image.BICUBIC)


def curve(*points, steps=24):
    """A Bezier curve through two, three or four points."""
    out = []
    for n in range(steps + 1):
        t, p = n / steps, list(points)
        while len(p) > 1:
            p = [(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) for a, b in zip(p, p[1:])]
        out.append(p[0])
    return out


# In a square of 108, like Android's icons. assets/logo.svg holds the same shapes.
BOXES = (((31, 41.5), (255, 255, 255, 178)), ((50.5, 41.5), (255, 255, 255, 178)), ((40.75, 27), (61, 220, 132, 255)))
HULL = (
    curve((25.1, 57.6), (25.6, 56.5), (27.5, 56.5)) + curve((68.2, 56.5), (70.4, 56.5), (71.7, 54.6))
    + curve((74.2, 50.7), (75.5, 48.8), (77.7, 48.8)) + curve((82.4, 48.8), (85.2, 48.8), (84.7, 52.1))
    + curve((78.6, 68.9), (76.6, 74.2), (71.1, 74.2)) + curve((36.4, 74.2), (30.6, 74.2), (28.8, 68.7))
)
WAVE = [p for n in range(6) for p in curve(
    (28 + n * 8.667, 81.5 - 2.6 * (n % 2)), (32.3 + n * 8.667, 81.5 - 2.6 * (n % 2)),
    (32.4 + n * 8.667, 78.9 + 2.6 * (n % 2)), (36.667 + n * 8.667, 78.9 + 2.6 * (n % 2)))]


def mark(scale=1.0):
    """A ship with containers on deck. The green one runs."""
    m = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    k = S / 77 * scale
    at = lambda p: (S / 2 + (p[0] - 54) * k, S / 2 + (p[1] - 54) * k)

    def layer(draw):
        new = Image.new('RGBA', (S, S), (0, 0, 0, 0))
        draw(ImageDraw.Draw(new))
        m.alpha_composite(new)

    for (x, y), color in BOXES:
        layer(lambda d: d.rounded_rectangle((*at((x, y)), *at((x + 17, y + 12))), 2.8 * k, fill=color))
    layer(lambda d: d.polygon([at(p) for p in HULL], fill=(255, 255, 255, 255)))

    def wave(d):
        r = 1.7 * k
        for a, b in zip(WAVE, WAVE[1:]):
            for n in range(8):
                x, y = at((a[0] + (b[0] - a[0]) * n / 8, a[1] + (b[1] - a[1]) * n / 8))
                d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 255, 255, 140))
    layer(wave)
    return m


def save(img, path, size):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(path)


full = gradient().convert('RGBA')
full.alpha_composite(mark())
ios = f'{ROOT}/ios/Runner/Assets.xcassets/AppIcon.appiconset'
for i in json.load(open(f'{ios}/Contents.json'))['images']:
    save(full.convert('RGB'), f"{ios}/{i['filename']}", round(float(i['size'].split('x')[0]) * int(i['scale'][0])))

res = f'{ROOT}/android/app/src/main/res'
corners = Image.new('L', (S, S), 0)
ImageDraw.Draw(corners).rounded_rectangle((0, 0, S - 1, S - 1), 420, fill=255)
legacy = full.copy()
legacy.putalpha(corners)
for name, px in (('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)):
    save(legacy, f'{res}/mipmap-{name}/ic_launcher.png', px)
    save(mark(0.62), f'{res}/mipmap-{name}/ic_launcher_foreground.png', round(px * 2.25))
    save(gradient(), f'{res}/mipmap-{name}/ic_launcher_background.png', round(px * 2.25))
os.makedirs(f'{res}/mipmap-anydpi-v26', exist_ok=True)
open(f'{res}/mipmap-anydpi-v26/ic_launcher.xml', 'w').write('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
''')
save(full.convert('RGB'), f'{ROOT}/docs/icon.png', 256)
