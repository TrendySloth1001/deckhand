"""Draws the app icon in every size. Needs Pillow: python3 tool/make_icon.py"""
import json, os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = 2048
TOP, BOTTOM = (122, 42, 245), (84, 16, 190)


def gradient():
    line = Image.new('RGB', (1, S))
    for y in range(S):
        t = y / (S - 1)
        line.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))
    return line.resize((S, S))


def mark(scale=1.0):
    """Three decks with a status light on each, the top one lit."""
    m = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(m)
    w, h, gap = 1130 * scale, 282 * scale, 74 * scale
    x0, y0 = (S - w) / 2, (S - (3 * h + 2 * gap)) / 2
    for i, alpha in enumerate((255, 205, 155)):
        y = y0 + i * (h + gap)
        layer = Image.new('RGBA', (S, S), (0, 0, 0, 0))
        ld = ImageDraw.Draw(layer)
        ld.rounded_rectangle((x0, y, x0 + w, y + h), 84 * scale, fill=(255, 255, 255, alpha))
        r, cx, cy = 50 * scale, x0 + w - 160 * scale, y + h / 2
        ld.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(38, 190, 98, 255) if i == 0 else (84, 16, 190, 255))
        ld.rounded_rectangle((x0 + 120 * scale, cy - 24 * scale, x0 + (520 - i * 90) * scale, cy + 24 * scale), 24 * scale, fill=(84, 16, 190, 255))
        m.alpha_composite(layer)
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
