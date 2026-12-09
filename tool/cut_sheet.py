import sys
from PIL import Image
names=sys.argv[2:]; out=sys.argv[1]
tiles=[]
for n in names:
    im=Image.open(n).convert('RGBA'); im.thumbnail((380,380))
    for bg in [(40,60,120),(255,248,232)]:
        t=Image.new('RGBA',(300,400),bg+(255,)); t.alpha_composite(im,((300-im.width)//2,(400-im.height)//2)); tiles.append(t)
s=Image.new('RGBA',(300*len(names),800))
for i,t in enumerate(tiles): s.paste(t,((i//2)*300,(i%2)*400))
s.convert('RGB').save(out)
