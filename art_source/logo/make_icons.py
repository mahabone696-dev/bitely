#!/usr/bin/env python3
"""Generate Android launcher icons + in-app logo from kcalora_logo_a.jpg (logo A)."""
import numpy as np
from PIL import Image, ImageDraw

SRC = '/workspace/kcalora_logo_a.jpg'
RES = '/workspace/bitely_flutter/android/app/src/main/res'
APP_ASSET = '/workspace/bitely_flutter/assets/art/logo_kcalora.png'

src = Image.open(SRC).convert('RGB')
im = np.asarray(src).astype(float)
H, W, _ = im.shape

# Outer black region (outside the rounded-square tile), found by flood fill from the corners.
m = src.copy()
for p in [(0, 0), (W - 1, 0), (0, H - 1), (W - 1, H - 1)]:
    ImageDraw.floodfill(m, p, (255, 0, 255), thresh=12)
mm = np.asarray(m)
outer = (mm[..., 0] == 255) & (mm[..., 1] == 0) & (mm[..., 2] == 255)
# soften tile edge: alpha of tile = 1 inside tile, anti-aliased by distance of luminance
lum_all = im @ np.array([0.299, 0.587, 0.114])
tile_alpha = np.clip((lum_all - 3) / 9, 0, 1)
tile_alpha[~outer] = 1.0

# Ring + glow extraction: coloured pixels (saturation) above charcoal background.
bg = np.array([23., 23., 25.])
col = im.max(2) - im.min(2)
lum = (im - bg) @ np.array([0.3, 0.59, 0.11])
score = np.maximum(col, lum)
ring_a = np.clip((score - 4) / 20, 0, 1)
ring_a[outer] = 0
yy, xx = np.mgrid[0:H, 0:W]
cx, cy = 512.0, 504.0
r = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
ring_a *= np.clip((360 - r) / 30, 0, 1)  # drop faint tile-rim artefacts far from the ring
ring = Image.fromarray(np.dstack([im, ring_a * 255]).astype(np.uint8), 'RGBA')

def premul_resize(img, size):
    return img.convert('RGBa').resize(size, Image.LANCZOS).convert('RGBA')

# ---------- 1) Legacy mipmap icons: image as-is ----------
for d, px in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
    src.resize((px, px), Image.LANCZOS).save(f'{RES}/mipmap-{d}/ic_launcher.png', optimize=True)

# ---------- 2) Adaptive foreground: ring, scaled into the 66dp safe zone ----------
# ring glow extent (alpha>0.05) measured ~353px from centre. 66dp safe zone -> radius 33dp.
# Map 1 source px -> 60dp/1024 canvas: diameter 2*353 -> 41.4dp? compute below.
glow_r = r[ring_a > 0.05].max()
target_r_dp = 30.0  # keep glow inside the 33dp-radius (66dp) safe circle
scale_dp = target_r_dp / glow_r  # dp per source px
print('glow radius px', glow_r, '-> diameter dp', 2 * glow_r * scale_dp, 'ring body (a>0.5) diam dp', 2 * r[ring_a > 0.5].max() * scale_dp)

fg_layers = {}
for d, mult in [('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)]:
    canvas_px = int(round(108 * mult))
    s = scale_dp * mult  # px per source px
    # crop a square around centre covering the ring
    half = 380
    box = (int(cx - half), int(cy - half), int(cx + half), int(cy + half))
    crop = ring.crop(box)
    new = int(round(crop.width * s))
    crop = premul_resize(crop, (new, new))
    canvas = Image.new('RGBA', (canvas_px, canvas_px), (0, 0, 0, 0))
    off = (canvas_px - new) // 2
    canvas.alpha_composite(crop, (off, off))
    canvas.save(f'{RES}/drawable-{d}/ic_launcher_foreground.png', optimize=True)
    fg_layers[d] = canvas
    # monochrome (Android 13 themed icons): white silhouette of the ring
    a = np.asarray(canvas)[..., 3].astype(float) / 255
    mono_a = np.clip((a - 0.35) / 0.3, 0, 1)  # solid ring body, drop halo
    mono = np.dstack([np.full_like(mono_a, 255)] * 3 + [mono_a * 255]).astype(np.uint8)
    Image.fromarray(mono, 'RGBA').save(f'{RES}/drawable-{d}/ic_launcher_monochrome.png', optimize=True)

# ---------- 3) In-app logo: tile with transparent outside, 512px ----------
app = np.dstack([im, tile_alpha * 255]).astype(np.uint8)
appimg = Image.fromarray(app, 'RGBA')
# crop to tile bounds (65..959, 54..954) + small margin
appimg = appimg.crop((65 - 4, 54 - 4, 959 + 5, 954 + 5))
side = max(appimg.size)
sq = Image.new('RGBA', (side, side), (0, 0, 0, 0))
sq.alpha_composite(appimg, ((side - appimg.width) // 2, (side - appimg.height) // 2))
premul_resize(sq, (512, 512)).save(APP_ASSET, optimize=True)
print('done')
