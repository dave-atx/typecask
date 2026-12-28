#!/usr/bin/env python3
"""Readies a release's catalog and previews for the site, once site-catalog.sh has put them in site/.

    scripts/site-data.py CATALOG PREVIEWS

- Each preview is renamed by what's in it, HASH.ttf, and the catalog's previewFile follows, so a browser can
  keep it for good (site/static/_headers). The app's own names stay the same from one release to the next, so
  under those a browser had to ask about every preview on every page.
- Each preview is made one that Chrome and Firefox take (for_browsers), as the app's Core Text already does.
- A cask with no popularity rank gets UNRANKED, which sorts it last, as the app does. Hugo sorts a missing
  value first. _partials/rank.html shows no number for it.
- A link in a description that isn't a whole address is made one, as build-catalog.py's web_link() does: the
  catalogs of releases up to 1.2.1 have a few.
"""

import hashlib
import itertools
import json
import pathlib
import re
import struct
import sys
import urllib.parse

UNRANKED = 99999  # site/layouts/_partials/rank.html knows it too
REPEAT, OVERLAP = 0x08, 0x40  # flags of a glyf point


def for_browsers(data):
    """The font with the overlap flag cleared from every point of a glyph but its first. OpenType reads it only
    there, and Chrome and Firefox refuse a font that has it on another: Iosevka and the fonts built from it do, and
    their samples came out in the page's own font. The checksums stay as they were, since browsers work out their own."""
    font = bytearray(data)
    tables = {}
    for record in range(12, 12 + 16 * struct.unpack_from(">H", font, 4)[0], 16):
        tables[bytes(font[record : record + 4])] = struct.unpack_from(">I", font, record + 8)[0]
    if b"glyf" not in tables:
        return data
    glyphs = struct.unpack_from(">H", font, tables[b"maxp"] + 4)[0]
    long_offsets = struct.unpack_from(">h", font, tables[b"head"] + 50)[0]
    offsets = struct.unpack_from(f">{glyphs + 1}{'I' if long_offsets else 'H'}", font, tables[b"loca"])
    scale = 1 if long_offsets else 2
    for start, end in itertools.pairwise(offsets):
        at = tables[b"glyf"] + start * scale
        if start == end or (contours := struct.unpack_from(">h", font, at)[0]) <= 0:
            continue
        at += 10 + 2 * contours
        points = struct.unpack_from(">H", font, at - 2)[0] + 1
        at += 2 + struct.unpack_from(">H", font, at)[0]
        point = 0
        while point < points:
            if point:
                font[at] &= ~OVERLAP
            repeats = font[at + 1] if font[at] & REPEAT else 0
            at += 2 if font[at] & REPEAT else 1
            point += 1 + repeats
    return bytes(font)


def whole_link(match):
    href = match[1]
    if re.match(r"[\w-]+(\.[\w-]+)+/", href):
        href = f"https://{href}"
    return f"]({urllib.parse.urljoin('https://fonts.google.com/', href)})"


def main():
    catalog_path, previews = map(pathlib.Path, sys.argv[1:])
    catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
    names = {}
    for path in sorted(previews.iterdir()):
        font = path.read_bytes()
        if (fixed := for_browsers(font)) != font:
            path.write_bytes(fixed)
        names[path.name] = hashlib.sha256(fixed).hexdigest()[:16] + path.suffix
        path.rename(previews / names[path.name])
    for cask in catalog["casks"]:
        cask["previewFile"] = names[cask["previewFile"]]
        cask.setdefault("popularity", UNRANKED)
        if description := cask.get("description"):
            cask["description"] = re.sub(r"\]\(([^()\s]+)\)", whole_link, description)
    catalog_path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
