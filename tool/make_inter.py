"""Instance static Inter (SIL OFL 1.1) weights from the variable font and subset to Latin + the symbols the app uses."""
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from fontTools import subset
import os, sys
src = sys.argv[1]
out = '../assets/fonts'
chars = '±·×÷–—…→−≈≤≥▲▼←↑↓✓★✦°•€£¥%‰'
uni = list(range(0x20, 0x7F)) + list(range(0xA0, 0x180)) + [ord(c) for c in chars] + list(range(0x2000, 0x2070))
def build(name, opsz, w):
    f = TTFont(src)
    s = instancer.instantiateVariableFont(f, {'wght': w, 'opsz': opsz}, updateFontNames=False)
    o = subset.Options(); o.layout_features = ['kern', 'liga', 'calt', 'tnum', 'case', 'ss01', 'cv11']; o.notdef_outline = True
    sub = subset.Subsetter(o); sub.populate(unicodes=uni); sub.subset(s)
    p = f'{out}/{name}_{w}.ttf'; s.save(p); print(p, os.path.getsize(p))
for w in (400, 500, 600, 700): build('inter', 14, w)
for w in (600, 700, 800): build('inter_display', 32, w)
