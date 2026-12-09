from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from fontTools import subset
import os, shutil
out='../assets/fonts'; os.makedirs(out, exist_ok=True)
chars='±·×÷–—…→−≈≤▲▼←↑↓✓★✦'
def inst(src, name, w, extra={}):
    f=TTFont(src); loc={'wght':w, **extra}
    s=instancer.instantiateVariableFont(f, loc, updateFontNames=False)
    p=f'{out}/{name}_{w}.ttf'; s.save(p); return p
for w in (500,600,700): inst('src_fredoka_Fredoka','fredoka',w,{'wdth':100})
for w in (400,500,600,700,800): inst('src_nunito_Nunito','nunito',w)
miss=[]
for c in chars:
    for fam in ('fredoka_600','nunito_400'):
        if ord(c) not in TTFont(f'{out}/{fam}.ttf').getBestCmap(): miss.append((fam,c))
print('missing', miss)
# fallback: subset Noto Sans + Noto Sans Symbols(2) to just these symbols
base='/usr/share/fonts/truetype/sand-box/google/'
cands=[base+'Noto Sans/NotoSans-VariableFont_wdth,wght.ttf', base+'Noto Sans Symbols/NotoSansSymbols-VariableFont_wght.ttf']
import glob; cands+=glob.glob(base+'Noto Sans Symbols 2/*.ttf')
need=set(ord(c) for c in chars); done=False
for src in cands:
    f=TTFont(src); cm=f.getBestCmap(); have=need & set(cm)
    print(os.path.basename(src), 'covers', ''.join(chr(x) for x in sorted(have)))
