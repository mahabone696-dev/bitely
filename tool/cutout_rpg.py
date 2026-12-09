"""Cut out hero companions (rembg ISNet): python tool/cutout_rpg.py knight mage ..."""
import sys
from PIL import Image
from rembg import remove, new_session
sess = new_session('isnet-general-use')
for n in sys.argv[1:]:
    src = Image.open(f'art_source/rpg_{n}.jpg').convert('RGB')
    out = remove(src, session=sess, post_process_mask=True)
    bb = out.getchannel('A').point(lambda v: 255 if v > 20 else 0).getbbox(); pad = 12
    bb = (max(0, bb[0]-pad), max(0, bb[1]-pad), min(out.width, bb[2]+pad), min(out.height, bb[3]+pad))
    out.crop(bb).save(f'/tmp/cut_rpg2_{n}.png')
    print(n, src.size, bb, flush=True)
