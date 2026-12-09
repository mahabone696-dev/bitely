"""Shrink a cut-out PNG: max 600 px, 256-colour palette with alpha (keeps edges soft)."""
import sys
from PIL import Image
for src, dst in zip(sys.argv[1::2], sys.argv[2::2]):
    im = Image.open(src).convert('RGBA')
    im.thumbnail((600, 600), Image.LANCZOS)
    try:
        q = im.quantize(colors=256, method=Image.Quantize.LIBIMAGEQUANT, dither=Image.Dither.FLOYDSTEINBERG)
        how = 'libimagequant'
    except Exception:
        q = im.quantize(colors=256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.FLOYDSTEINBERG)
        how = 'fastoctree'
    q.save(dst, optimize=True)
    print(dst, im.size, how)
