"""Erzeugt die App-Icons (Assets.xcassets/AppIcon.appiconset). Aufruf: python tools/render.py ."""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

root = sys.argv[1] if len(sys.argv) > 1 else "."
S = 1024

img = Image.new("RGB", (S, S))
d = ImageDraw.Draw(img)
top, bottom = (44, 44, 50), (10, 10, 12)
for y in range(S):
    t = y / (S - 1)
    d.line([(0, y), (S, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)))

# roter Kreis mit Play-Dreieck und hellem Ring
d.ellipse([222, 150, 802, 730], fill=(236, 32, 36))
d.ellipse([222, 150, 802, 730], outline=(255, 255, 255), width=18)
d.polygon([(445, 315), (445, 565), (660, 440)], fill=(255, 255, 255))

# „12“ darunter (iOS 12)
try:
    font = ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", 190)
except OSError:
    font = ImageFont.load_default()
text = "12"
w = d.textlength(text, font=font)
d.text(((S - w) / 2, 735), text, font=font, fill=(255, 255, 255))

out = os.path.join(root, "Youto12", "Assets.xcassets", "AppIcon.appiconset")
os.makedirs(out, exist_ok=True)
for size in (40, 58, 60, 80, 87, 120, 180, 1024):
    img.resize((size, size), Image.LANCZOS).save(os.path.join(out, f"icon-{size}.png"))
img.save(os.path.join(root, "docs", "icon.png"))
print("ok")
