#!/usr/bin/env python3
"""Logo mDOSBOX, même style que mSCUMM : « m » orange bonbon + « DOSBOX » en pierre fissurée.
Sortie : logo complet + une couche PNG par lettre (pour l'animation du splash) + layout.json."""
import json, os, random, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageChops, ImageFilter

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).parent / "out"
OUT.mkdir(parents=True, exist_ok=True)
SS = 4  # suréchantillonnage
GREEN_FONT = "/Library/Fonts/Nunito-Black.ttf"
STONE_FONT = "/System/Library/Fonts/Supplemental/Impact.ttf"
OUTLINE = (58, 58, 58, 255)

def font(path, size):
    return ImageFont.truetype(path, size * SS)

def shift(img, dx, dy):
    return ImageChops.offset(img, dx, dy)

def glyph_masks(ch, f, ow, w, h, base):
    fill = Image.new("L", (w, h), 0)
    ImageDraw.Draw(fill).text((24 * SS, base), ch, font=f, fill=255, anchor="ls")
    out = Image.new("L", (w, h), 0)
    ImageDraw.Draw(out).text((24 * SS, base), ch, font=f, fill=255, anchor="ls", stroke_width=ow * SS)
    return fill, out

def paint(mask, color):
    layer = Image.new("RGBA", mask.size, color)
    layer.putalpha(mask)
    return layer

def over(dst, src):
    dst.alpha_composite(src)

def cracks(fill_mask, rnd):
    """Fissures en escalier (segments horizontaux et verticaux), comme sur le « VM » de ScummVM."""
    w, h = fill_mask.size
    dark = Image.new("L", (w, h), 0)
    light = Image.new("L", (w, h), 0)
    dd, dl = ImageDraw.Draw(dark), ImageDraw.Draw(light)
    bbox = fill_mask.getbbox()
    for _ in range(3):
        x = rnd.randint(bbox[0] + 20 * SS, bbox[2] - 20 * SS)
        y = rnd.randint(bbox[1] + 20 * SS, bbox[3] - 20 * SS)
        horiz = rnd.random() < 0.5
        for _ in range(rnd.randint(3, 5)):
            step = rnd.randint(10, 34) * SS * rnd.choice((-1, 1))
            nx, ny = (x + step, y) if horiz else (x, y + step)
            dd.line([(x, y), (nx, ny)], fill=255, width=3 * SS)
            dl.line([(x + 2 * SS, y + 2 * SS), (nx + 2 * SS, ny + 2 * SS)], fill=255, width=2 * SS)
            x, y, horiz = nx, ny, not horiz
    return ImageChops.multiply(dark, fill_mask), ImageChops.multiply(light, fill_mask)

def render(ch, kind, seed, size, tilt):
    """Une lettre sur un canevas de 480 × (adv + 120) px, ligne de base à 380 px, inclinée de `tilt` degrés."""
    if kind == "green":
        f, ow, ext = font(GREEN_FONT, size), 12, 12
        top, bot, rim = (255, 178, 52, 255), (236, 132, 8, 255), (255, 218, 140, 255)
        low = (170, 88, 0, 255)
    else:
        f, ow, ext = font(STONE_FONT, size), 11, 10
        top, bot, rim = (206, 206, 206, 255), (168, 168, 168, 255), (240, 240, 240, 255)
        low = (118, 118, 118, 255)
    adv = f.getlength(ch) / SS
    W, H, base = int((adv + 120) * SS), 480 * SS, 380 * SS
    fill, outl = glyph_masks(ch, f, ow, W, H, base)
    # glyph_masks place le texte à x = 24 px : on recentre pour garder 60 px de marge de chaque côté
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    over(img, paint(shift(outl, 8 * SS, 12 * SS), (0, 0, 0, 70)))
    over(img, paint(outl, OUTLINE))
    down = shift(fill, 0, ext * SS)
    over(img, paint(ImageChops.multiply(ImageChops.lighter(down, fill), outl), low))
    grad = Image.new("RGBA", (W, H))
    gp = ImageDraw.Draw(grad)
    y0, y1 = base - int(size * 0.8) * SS, base
    for y in range(H):
        t = min(1, max(0, (y - y0) / max(1, y1 - y0)))
        gp.line([(0, y), (W, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(4)))
    grad.putalpha(fill)
    over(img, grad)
    edge = ImageChops.subtract(fill, shift(fill, 3 * SS, 3 * SS))
    over(img, paint(ImageChops.multiply(edge, fill), rim[:3] + (150,)))
    if kind == "stone":
        dark, light = cracks(fill, random.Random(seed))
        over(img, paint(light, (255, 255, 255, 120)))
        over(img, paint(dark, (70, 70, 70, 255)))
    # inclinaison aléatoire autour du centre de la lettre
    cx, cy = (24 * SS + f.getlength(ch) / 2), base - size * SS * 0.3
    img = img.rotate(tilt, resample=Image.BICUBIC, center=(cx, cy))
    return img, adv, 24 - 0

# Disposition en deux lignes : un grand « m » vert en haut, légèrement derrière « SCUMM » en pierre
# (lettres qui se touchent, légèrement penchées au hasard) qui le recouvre un peu par le bas.
TOP = [("D", 4.0), ("O", -3.0), ("S", 3.5), ("B", -2.5), ("O", 3.0), ("X", -3.5)]
TOP_SIZE, M_SIZE = 185, 640
CW, CH = 900 * SS, 580 * SS
canvas_back = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
canvas_front = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
rnd = random.Random(5)

placed = []  # (char, kind, image sur canevas complet, delay)
# rangée du haut
row_adv = []
glyphs = []
for i, (ch, tilt) in enumerate(TOP):
    img, adv, off = render(ch, "stone", 11 + i * 7, TOP_SIZE, tilt)
    glyphs.append((ch, img, adv, off))
    row_adv.append(adv)
row_w = sum(row_adv) - 6 * (len(TOP) - 1)
x = (CW / SS - row_w) / 2
base_top = 432
for i, (ch, img, adv, off) in enumerate(glyphs):
    jitter = rnd.randint(-5, 5)
    lay = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
    lay.alpha_composite(img, (int((x - off) * SS), int((base_top + jitter - 380) * SS)))
    placed.append((ch, "stone", lay, i))
    x += adv - 6
# « m » vert, derrière la rangée
mimg, madv, moff = render("m", "green", 3, M_SIZE, -3.0)
mx = (CW / SS - madv) / 2 - moff + 6
m_base = 330 + int(os.environ.get("M_DROP", "25"))
lay = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
lay.alpha_composite(mimg, (int(mx * SS), int((m_base - 380) * SS)))
FRONT_ALPHA = float(os.environ.get("FRONT_ALPHA", "0.86"))
if os.environ.get("FRONT_LEG", "1") == "1":
    # Essai : la dernière jambe du « m » repasse devant « SCUMM ». Coupe au creux avant cette jambe.
    alpha = lay.getchannel("A")
    bb = alpha.getbbox()
    row = int(bb[1] + (bb[3] - bb[1]) * 0.72)   # ligne qui traverse les deux arches
    cols = [alpha.getpixel((x, row)) > 200 for x in range(bb[0], bb[2])]
    x = len(cols) - 1
    while x > 0 and not cols[x]:
        x -= 1                       # marge transparente à droite
    while x > 0 and cols[x]:
        x -= 1                       # jambe de droite
    gap_end = x
    while x > 0 and not cols[x]:
        x -= 1                       # creux entre la jambe du milieu et celle de droite
    cut = bb[0] + (x + gap_end) // 2
    ycut = int(bb[1] + (bb[3] - bb[1]) * 0.55)   # seule la partie basse de la jambe passe devant
    back = lay.copy(); front = lay.copy()
    # la jambe reste entière derrière ; sa copie de devant est légèrement transparente (le « M » de SCUMM transparaît)
    mask = Image.new("L", lay.size, 255)
    ImageDraw.Draw(mask).rectangle([cut, ycut, CW, CH], fill=0)
    front.putalpha(ImageChops.subtract(front.getchannel("A"), mask).point(lambda v: int(v * FRONT_ALPHA)))
    placed.insert(0, ("m", "green", back, 5))
    placed.append(("m", "green", front, 5))   # dernier = tout devant
else:
    placed.insert(0, ("m", "green", lay, 5))   # premier = tout derrière

canvas = Image.new("RGBA", (CW, CH), (0, 0, 0, 0))
for ch, kind, lay, d in placed:
    canvas.alpha_composite(lay)
box = canvas.getbbox()
pad = 6 * SS
box = (max(0, box[0] - pad), max(0, box[1] - pad), min(CW, box[2] + pad), min(CH, box[3] + pad))
full = canvas.crop(box).resize(((box[2] - box[0]) // SS, (box[3] - box[1]) // SS), Image.LANCZOS)
full.save(OUT / "mdosbox-logo.png")

layout = {"width": full.width, "height": full.height, "letters": []}
for i, (ch, kind, lay, d) in enumerate(placed):
    l = lay.crop(box).resize(full.size, Image.LANCZOS)
    b = l.getbbox()
    l.crop(b).save(OUT / f"mdosbox-logo-{i}.png")
    layout["letters"].append({"char": ch, "kind": kind, "delay": d, "x": b[0], "y": b[1], "w": b[2] - b[0], "h": b[3] - b[1]})
(OUT / "layout.json").write_text(json.dumps(layout, indent=1))
print(full.size)
