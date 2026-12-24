"""Dessine l'icône : une note dont la hampe rappelle la barre A-Z."""
import pathlib
from PIL import Image, ImageDraw

RES = pathlib.Path(__file__).resolve().parent / 'android/res'
BG, FG, TICK = (0x0C, 0x1D, 0x21), (0xFF, 0x9B, 0x73), (0x9C, 0xCB, 0xD1)


def note(draw, s, fg, tick, scale=1.0):
    def p(v):
        return (s / 2 + (v - 50) * s / 100 * scale)
    draw.ellipse([p(28), p(58), p(50), p(76)], fill=fg)
    draw.rounded_rectangle([p(44), p(24), p(50), p(68)], p(53) - p(50), fill=fg)
    draw.polygon([(p(47), p(24)), (p(66), p(33)), (p(66), p(46)), (p(47), p(37))], fill=fg)
    for i, w in enumerate((8, 5, 8, 5, 8)):
        y = 52 + i * 6
        draw.rounded_rectangle([p(72 - w), p(y), p(72), p(y + 2.6)], p(51) - p(50), fill=tick)


def save(img, folder, name, size):
    d = RES / folder
    d.mkdir(parents=True, exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(d / name)


S = 1024
legacy = Image.new('RGBA', (S, S))
d = ImageDraw.Draw(legacy)
d.rounded_rectangle([0, 0, S - 1, S - 1], 220, fill=BG)
note(d, S, FG, TICK, 1.15)
front = Image.new('RGBA', (S, S))
note(ImageDraw.Draw(front), S, FG, TICK, 0.85)
white = Image.new('RGBA', (S, S))
note(ImageDraw.Draw(white), S, (255,) * 3, (255,) * 3, 1.6)
for dpi, k in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
    save(legacy, f'mipmap-{dpi}', 'ic_launcher.png', int(48 * k))
    save(front, f'mipmap-{dpi}', 'ic_launcher_foreground.png', int(108 * k))
    save(white, f'drawable-{dpi}', 'ic_notification.png', int(24 * k))
(RES / 'mipmap-anydpi-v26').mkdir(exist_ok=True)
(RES / 'mipmap-anydpi-v26/ic_launcher.xml').write_text('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
''')
(RES / 'values').mkdir(exist_ok=True)
(RES / 'values/ic_launcher_colors.xml').write_text('''<?xml version="1.0" encoding="utf-8"?>
<resources><color name="ic_launcher_background">#0C1D21</color></resources>
''')
# L'icône de notification est cherchée par son nom : sans cette règle, la
# version release la supprimerait comme inutilisée.
(RES / 'raw').mkdir(exist_ok=True)
(RES / 'raw/keep.xml').write_text('''<?xml version="1.0" encoding="utf-8"?>
<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@drawable/ic_notification"/>
''')
