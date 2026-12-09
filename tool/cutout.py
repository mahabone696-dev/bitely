"""Background removal for companion art: rembg (U^2-Net / ISNet) -> trim -> max 700px PNG."""
import sys
from PIL import Image
from rembg import remove, new_session
model = sys.argv[1]
names = sys.argv[2:]
sess = new_session(model)
for n in names:
    src = Image.open(f'art_source/{n}.jpg').convert('RGB')
    out = remove(src, session=sess, post_process_mask=True)
    a = out.getchannel('A')
    bbox = a.point(lambda v: 255 if v > 20 else 0).getbbox()
    pad = 12
    bbox = (max(0, bbox[0]-pad), max(0, bbox[1]-pad), min(out.width, bbox[2]+pad), min(out.height, bbox[3]+pad))
    out = out.crop(bbox)
    out.thumbnail((700, 700), Image.LANCZOS)
    out.save(f'/tmp/cut_{model}_{n}.png', optimize=True)
    print(n, out.size, flush=True)
