#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Writes diskfont.library's test fonts: one TrueType font made here,
as it is, as WOFF, as WOFF2 with its glyf, loca and hmtx transformed and
with none transformed, and a collection of two as TrueType and WOFF2.

usage: woff-fixtures.py OUTDIR
Needs fontTools with brotli, and woff2_compress for the collection."""

import os
import subprocess
import sys

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont, woff2
from fontTools.ttLib.ttCollection import TTCollection


def glyphs(heavy):
    """The glyphs: a box, nothing, two simple ones of every sort of
    step, and two made of others, one with instructions."""
    made = {}
    pen = TTGlyphPen(None)
    pen.moveTo((50, 0)); pen.lineTo((50, 700)); pen.lineTo((450, 700)); pen.lineTo((450, 0)); pen.closePath()
    made[".notdef"] = pen.glyph()
    made["space"] = TTGlyphPen(None).glyph()
    # 'A': steps of 0, short ones, ones of 12 bits and of 16, and curves.
    pen = TTGlyphPen(None)
    pen.moveTo((10, 0)); pen.lineTo((300 + heavy, 712)); pen.lineTo((310 + heavy, 712))
    pen.qCurveTo((600, 400), (620, 0)); pen.lineTo((540, 0)); pen.lineTo((540, 1)); pen.closePath()
    pen.moveTo((200, 200)); pen.lineTo((420, 200)); pen.lineTo((310, 480)); pen.closePath()
    pen.moveTo((-3000, -2000)); pen.lineTo((-2990, -2000)); pen.lineTo((4000, 3000)); pen.closePath()
    made["A"] = pen.glyph()
    # 'B': two contours, many off-curve points, steps of every size the
    # triplets know.
    pen = TTGlyphPen(None)
    pen.moveTo((80, 0))
    x, y = 80, 0
    for dx, dy in [(0, 9), (0, 300), (9, 0), (300, 0), (5, 7), (40, -60), (-200, 250), (700, -900), (-1, 1), (0, 1300), (1300, 0)]:
        x += dx; y += dy
        pen.lineTo((x, y))
    pen.qCurveTo((x + 50, y + 80), (x - 70, y + 160), (x, y + 240))
    pen.closePath()
    pen.moveTo((120, 60)); pen.qCurveTo((200, 0), (260, 60), (200, 120), (120, 60)); pen.closePath()
    made["B"] = pen.glyph()
    made["B"].program = None
    pen = TTGlyphPen(made)
    pen.addComponent("A", (1, 0, 0, 1, 0, 0))
    pen.addComponent("B", (0.5, 0, 0, 0.75, 700, -40))
    made["C"] = pen.glyph()
    pen = TTGlyphPen(made)
    pen.addComponent("B", (1, 0.25, -0.25, 1, 1000, 300))
    made["D"] = pen.glyph()
    pen = TTGlyphPen(None)
    pen.moveTo((0, 0)); pen.lineTo((0, 500)); pen.lineTo((500, 500))
    if heavy:
        # A glyph of another length: the two fonts' loca tables differ.
        pen.lineTo((500, 250))
    pen.closePath()
    made["E"] = pen.glyph()
    return made


def build(path, name, heavy):
    order = [".notdef", "space", "A", "B", "C", "D", "E"]
    fb = FontBuilder(1000, isTTF=True)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap({0x20: "space", 0x41: "A", 0x42: "B", 0x43: "C", 0x44: "D", 0x45: "E"})
    made = glyphs(heavy)
    from fontTools.ttLib.tables import ttProgram
    program = ttProgram.Program()
    program.fromBytecode(bytes([0xB0, 0x01, 0x4B]))  # PUSHB 1, MPPEM
    made["B"].program = program
    made["D"].program = program
    fb.setupGlyf(made)
    glyf = fb.font["glyf"]
    # The first point of 'E' says its contours overlap.
    glyf["E"].flags[0] |= 0x40
    # The last two advances alike: hmtx ends in side bearings alone.
    advances = {".notdef": 500, "space": 250 + heavy, "A": 640, "B": 1500, "C": 1800, "D": 900, "E": 900}
    metrics = {}
    for glyph in order:
        g = glyf[glyph]
        g.recalcBounds(glyf)
        metrics[glyph] = (advances[glyph], getattr(g, "xMin", 0) if g.numberOfContours else 0)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=800, descent=-200)
    fb.setupNameTable({"familyName": name, "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=800, sTypoDescender=-200, usWinAscent=800, usWinDescent=200, usWeightClass=700 if heavy else 400)
    fb.setupPost()
    fb.font.save(path)


def longwords(path, out):
    """`path` written to `out` with loca in longwords, which fontTools
    writes only where the short form cannot hold the places."""
    import array
    from fontTools.ttLib.tables import _l_o_c_a

    def compile_long(self, font):
        places = array.array("I", self.locations)
        if sys.byteorder != "big":
            places.byteswap()
        font["head"].indexToLocFormat = 1
        return places.tobytes()

    _l_o_c_a.table__l_o_c_a.compile = compile_long
    font = TTFont(path)
    for tag in ["glyf", "loca", "head"]:
        font[tag]
    font.save(out)
    assert TTFont(out)["head"].indexToLocFormat == 1


def main():
    out = sys.argv[1]
    face = os.path.join(out, "face.ttf")
    build(face, "Data Sans", 0)
    font = TTFont(face)
    assert font["hhea"].numberOfHMetrics < font["maxp"].numGlyphs
    font.flavor = "woff"
    font.save(os.path.join(out, "face.woff"))
    woff2.compress(face, os.path.join(out, "face.woff2"), transform_tables={"glyf", "loca", "hmtx"})
    woff2.compress(face, os.path.join(out, "face-plain.woff2"), transform_tables=set())
    # The same font with its glyphs' places in longwords, as a large font
    # has them: head, which says so, comes after glyf in the directory.
    long_ttf = os.path.join(out, "face-long.ttf")
    longwords(face, long_ttf)
    woff2.compress(long_ttf, os.path.join(out, "face-long.woff2"), transform_tables={"glyf", "loca", "hmtx"})
    os.remove(long_ttf)
    # A collection of two that share their glyphs' tables but for one.
    heavy = os.path.join(out, "heavy.ttf")
    build(heavy, "Data Sans Heavy", 40)
    collection = TTCollection()
    collection.fonts = [TTFont(face), TTFont(heavy)]
    pair = os.path.join(out, "pair.ttc")
    collection.save(pair, shareTables=True)
    os.remove(heavy)
    subprocess.run(["woff2_compress", pair], check=True, stdout=subprocess.DEVNULL)
    # What the transforms gave, to know the cases are there.
    for name in ["face.woff2", "face-plain.woff2", "face-long.woff2", "pair.woff2"]:
        data = open(os.path.join(out, name), "rb").read()
        print(name, len(data), "bytes")


if __name__ == "__main__":
    main()
