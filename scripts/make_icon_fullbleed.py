"""Turns the designed icon (Resources/AppIcon-1024.png, rounded body with transparent margin)
into a full-bleed square. macOS 26 masks a full-bleed square to its own icon shape; an icon
that brings its own rounded shape and margin gets shown on a grey tile instead.
Usage: make_icon_fullbleed.py <designed-1024.png> <out-1024.png>"""
import sys
from PIL import Image
src = Image.open(sys.argv[1]).convert("RGBA")
body = src.crop((100, 100, 924, 924)).resize((1024, 1024), Image.LANCZOS)
bg = Image.new("RGBA", (1, 256))
for i in range(256):
    t = i / 255
    bg.putpixel((0, i), tuple(int(a + (b - a) * t) for a, b in zip((92, 84, 255, 255), (30, 22, 110, 255))))
bg = bg.resize((1024, 1024), Image.BICUBIC)
bg.alpha_composite(body)
bg.save(sys.argv[2])
