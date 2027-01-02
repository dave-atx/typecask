#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = ["fonttools==4.67.0", "brotli==1.2.0"]
# ///
"""Writes site/assets/js/lib/blank-font.js, a font with one all but empty glyph, eight ems wide, for every
character there is.

The shortlist's Compare puts it after each font it measures. A character eight ems wide is one the font before it hasn't got.
"""

import base64
import io
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib.tables._c_m_a_p import CmapSubtable

OUT = Path(__file__).resolve().parent.parent / "site" / "assets" / "js" / "lib" / "blank-font.js"


def main():
    font = FontBuilder(1000, isTTF=True)
    font.setupGlyphOrder([".notdef", "blank"])
    font.setupCharacterMap({0x20: "blank"})
    # A speck, since browsers refuse a font with no outlines at all.
    pen = TTGlyphPen(None)
    for index, point in enumerate([(0, 0), (0, 1), (1, 0)]):
        (pen.lineTo if index else pen.moveTo)(point)
    pen.closePath()
    speck = pen.glyph()
    font.setupGlyf({".notdef": speck, "blank": speck})
    font.setupHorizontalMetrics({".notdef": (8000, 0), "blank": (8000, 0)})
    font.setupHorizontalHeader(ascent=800, descent=-200)
    font.setupNameTable({"familyName": "Typecask Blank", "styleName": "Regular"})
    font.setupOS2()
    font.setupPost(keepGlyphNames=False)
    # Format 13 gives a range of characters one glyph, so all of Unicode takes one entry.
    every = CmapSubtable.newSubtable(13)
    every.platformID, every.platEncID, every.language = 3, 10, 0
    every.format, every.reserved, every.length, every.nGroups = 13, 0, 0, 0
    every.cmap = dict.fromkeys(range(0x20, 0x110000), "blank")
    font.font["cmap"].tables.append(every)
    font.font["head"].created = font.font["head"].modified = 0
    font.font.recalcTimestamp = False
    font.font.flavor = "woff2"
    data = io.BytesIO()
    font.font.save(data)
    encoded = base64.b64encode(data.getvalue()).decode()
    OUT.write_text(
        f'// From scripts/blank-font.py.\nexport const BLANK =\n  "data:font/woff2;base64,{encoded}";\nexport const EMS = 8;\n'
    )


if __name__ == "__main__":
    main()
