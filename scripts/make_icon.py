import sys
from PIL import Image, ImageDraw, ImageFilter
OUT = sys.argv[1] if len(sys.argv) > 1 else "Resources/AppIcon-1024.png"
S = 4
N = 1024 * S
def s(v): return int(round(v * S))
def lin_gradient(size, top, bottom):
    w, h = size
    g = Image.new("RGBA", (1, 256))
    for i in range(256):
        t = i / 255
        g.putpixel((0, i), tuple(int(top[k] + (bottom[k] - top[k]) * t) for k in range(4)))
    return g.resize((w, h), Image.BICUBIC)
def rounded_mask(size, box, r):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle(box, radius=r, fill=255)
    return m
CLEAR = lambda: Image.new("RGBA", (N, N), (0, 0, 0, 0))
img = CLEAR()
body = (s(100), s(100), s(924), s(924))
shadow = CLEAR()
ImageDraw.Draw(shadow).rounded_rectangle((body[0], body[1] + s(14), body[2], body[3] + s(14)), radius=s(185), fill=(10, 8, 40, 120))
img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(s(18))))
img.paste(lin_gradient((N, N), (92, 84, 255, 255), (30, 22, 110, 255)), (0, 0), rounded_mask((N, N), body, s(185)))
hl = lin_gradient((N, s(560)), (255, 255, 255, 55), (255, 255, 255, 0))
hl_full = CLEAR(); hl_full.paste(hl, (0, 0))
img.alpha_composite(Image.composite(hl_full, CLEAR(), rounded_mask((N, N), body, s(185))))
L, T, R, B = 168, 168, 856, 856
gap = 30
mid = (L + R) / 2
left = (L, T, mid - gap / 2, B)
rx0 = mid + gap / 2
rh = (B - T - 2 * gap) / 3
rows = [(rx0, T + i * (rh + gap), R, T + i * (rh + gap) + rh) for i in range(3)]
rad = 46
def tile(box, top, bottom, shadow_alpha=70):
    bx = tuple(s(v) for v in box)
    sh = CLEAR()
    ImageDraw.Draw(sh).rounded_rectangle((bx[0], bx[1] + s(8), bx[2], bx[3] + s(8)), radius=s(rad), fill=(8, 6, 40, shadow_alpha))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(s(10))))
    layer = CLEAR(); layer.paste(lin_gradient((bx[2] - bx[0], bx[3] - bx[1]), top, bottom), (bx[0], bx[1]))
    img.alpha_composite(Image.composite(layer, CLEAR(), rounded_mask((N, N), bx, s(rad))))
    d = ImageDraw.Draw(img)
    for i in range(3):
        cx, cy, r = box[0] + 40 + i * 30, box[1] + 38, 9
        d.ellipse((s(cx - r), s(cy - r), s(cx + r), s(cy + r)), fill=(255, 255, 255, 150) if top[0] < 200 else (70, 60, 170, 110))
tile(left, (110, 231, 249, 255), (59, 130, 246, 255))
for i, box in enumerate(rows):
    a = [255, 240, 225][i]
    tile(box, (255, 255, 255, a), (226, 228, 255, a))
pw, ph = 40, 190
px0, py0 = mid - pw / 2, 512 - ph / 2
glow = CLEAR()
ImageDraw.Draw(glow).rounded_rectangle((s(px0 - 10), s(py0 - 10), s(px0 + pw + 10), s(py0 + ph + 10)), radius=s(30), fill=(255, 220, 90, 170))
img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(s(16))))
d = ImageDraw.Draw(img)
d.rounded_rectangle((s(px0), s(py0), s(px0 + pw), s(py0 + ph)), radius=s(pw / 2), fill=(255, 205, 64, 255), outline=(255, 255, 255, 255), width=s(5))
for i in (-1, 0, 1):
    cy = 512 + i * 30
    d.ellipse((s(mid - 6), s(cy - 6), s(mid + 6), s(cy + 6)), fill=(90, 60, 10, 230))
img.resize((1024, 1024), Image.LANCZOS).save(OUT)
