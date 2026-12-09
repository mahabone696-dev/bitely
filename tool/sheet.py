from PIL import Image
import glob, sys
fs=sorted(glob.glob('docs/screens/[0-9]*.png'))
ims=[Image.open(f).convert('RGB') for f in fs]
w,h=ims[0].size; s=0.5; tw,th=int(w*s),int(h*s); cols=4
for part in range(0,len(ims),8):
    chunk=ims[part:part+8]; rows=(len(chunk)+cols-1)//cols
    sheet=Image.new('RGB',(cols*tw,rows*th),'white')
    for i,im in enumerate(chunk): sheet.paste(im.resize((tw,th)),((i%cols)*tw,(i//cols)*th))
    sheet.save(f'/tmp/sb{part//8}.png')
print(len(fs))
