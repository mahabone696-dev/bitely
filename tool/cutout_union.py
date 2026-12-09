import sys
from PIL import Image, ImageChops
from rembg import remove, new_session
sa, sb = new_session('isnet-general-use'), new_session('u2net')
for n in sys.argv[1:]:
    src = Image.open(f'art_source/rpg_{n}.jpg').convert('RGB')
    m = ImageChops.lighter(remove(src, session=sa, only_mask=True, post_process_mask=True).convert("L"), remove(src, session=sb, only_mask=True, post_process_mask=True).convert("L"))
    iso = remove(src, session=sa, only_mask=True, post_process_mask=True).convert("L")
    for tag, mask in (("union", m), ("isnet", iso)):
        out = src.convert("RGBA"); out.putalpha(mask)
        bb = mask.point(lambda v: 255 if v > 20 else 0).getbbox(); pad = 12
        bb = (max(0, bb[0]-pad), max(0, bb[1]-pad), min(out.width, bb[2]+pad), min(out.height, bb[3]+pad))
        out.crop(bb).save(f'/tmp/cut_{tag}_{n}.png')
    print(n, flush=True)
