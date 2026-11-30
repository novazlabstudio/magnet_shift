#!/usr/bin/env python3
"""Magnet Display Bold = Orbitron Bold + Türkçe harfler (ğ Ğ ş Ş İ).

Orbitron (SIL OFL 1.1) "Orbitron" adını Reserved Font Name olarak korur: değiştirilmiş sürüm başka adla
dağıtılmalı. Bu betik eksik harfleri fontun kendi parçalarından (breve, U+0307 nokta, U+0327 çengel) birleşik
glif olarak ekler ve aile adını "Magnet Display" yapar. Konumlar fontun kendi ç/Ç/ö/Ö birleşimlerinden alındı.

Kullanım (fontTools gerekir):  python3 tools/fonts/build_magnet_display.py
Girdi: tools/fonts/Orbitron-Bold.ttf   Çıktı: fonts/MagnetDisplay-Bold.ttf
"""
import os
from fontTools.ttLib import TTFont
from fontTools.ttLib.tables._g_l_y_f import Glyph, GlyphComponent

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "Orbitron-Bold.ttf")
DST = os.path.join(HERE, "..", "..", "fonts", "MagnetDisplay-Bold.ttf")

# (glif adı, unicode, taban, işaret, x, y)
NEW = [
    ("gbreve", 0x011F, "g", "breve", 184, -146),   # küçük harf aksan yüksekliği (ö'deki 640..772 aralığı)
    ("Gbreve", 0x011E, "G", "breve", 264, -6),     # büyük harf aksan yüksekliği (Ö'deki 780..912)
    ("scedilla", 0x015F, "s", "uni0327", -80, 0),  # ç'deki gibi: tabanın ortası + 7
    ("Scedilla", 0x015E, "S", "uni0327", -2, 0),   # Ç'deki gibi: tabanın ortası + 14
    ("Idotaccent", 0x0130, "I", "uni0307", 108, 140),
]

f = TTFont(SRC)
glyf, hmtx = f["glyf"], f["hmtx"]
order = f.getGlyphOrder()
for name, cp, base, mark, x, y in NEW:
    g = Glyph()
    g.numberOfContours = -1
    g.components = []
    for gname, gx, gy in ((base, 0, 0), (mark, x, y)):
        c = GlyphComponent()
        c.glyphName, c.x, c.y, c.flags = gname, gx, gy, 0
        g.components.append(c)
    g.components[0].flags = 0x0200  # USE_MY_METRICS: tabanın ölçüleri
    glyf[name] = g                      # glyf sözlüğü adı glif sırasına kendisi ekler
    if name not in order:
        order.append(name)
    hmtx[name] = (hmtx[base][0], hmtx[base][1])
    for t in f["cmap"].tables:
        if t.isUnicode():
            t.cmap[cp] = name
for name, *_ in NEW:
    glyf[name].recalcBounds(glyf)

for rec in f["name"].names:
    s = rec.toUnicode()
    if rec.nameID == 0:
        rec.string = s + " Modified 2026 by novazlab (Magnet Shift): added Turkish glyphs gbreve, Gbreve, scedilla, Scedilla, Idotaccent."
    elif rec.nameID in (1, 16):
        rec.string = "Magnet Display"
    elif rec.nameID == 3:
        rec.string = "MagnetDisplay-Bold;novazlab;2026"
    elif rec.nameID == 4:
        rec.string = "Magnet Display Bold"
    elif rec.nameID == 6:
        rec.string = "MagnetDisplay-Bold"
f["maxp"].numGlyphs = len(order)
f.save(DST)
print("yazıldı:", os.path.normpath(DST))
