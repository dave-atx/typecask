#!/usr/bin/env python3
"""Prints, as JSON, the font files in the directories given whose only color is COLRv1.

    scripts/color-fonts.py DIR ...

Safari can't draw COLRv1, and draws a font whose color is only that as nothing at all rather than its
plain outlines, so the site shows a note in its place there (site/layouts/_partials/colrv1.html). A font
that also has an SVG table is left out: Safari draws that. site-catalog.sh runs this over the previews.

It reads only each file's table directory and COLR's version, with the standard library, so it runs
anywhere the site builds. A WOFF2 file's tables are compressed, so it has none to read and isn't listed.
"""

import json
import pathlib
import struct
import sys


def tables(data):
    """Each table's tag and offset, from the file's first font."""
    if data[:4] == b"ttcf":
        (offset,) = struct.unpack_from(">I", data, 12)
    else:
        offset = 0
    (count,) = struct.unpack_from(">H", data, offset + 4)
    found = {}
    for index in range(count):
        tag, _, start, _ = struct.unpack_from(">4sIII", data, offset + 12 + 16 * index)
        found[tag] = start
    return found


def colrv1_only(path):
    data = path.read_bytes()
    if data[:4] not in (b"\x00\x01\x00\x00", b"OTTO", b"true", b"ttcf"):
        return False
    found = tables(data)
    if b"COLR" not in found or b"SVG " in found:
        return False
    (version,) = struct.unpack_from(">H", data, found[b"COLR"])
    return version >= 1


def main():
    names = sorted(
        path.name
        for directory in sys.argv[1:]
        for path in pathlib.Path(directory).iterdir()
        if path.is_file() and colrv1_only(path)
    )
    json.dump(names, sys.stdout, indent=2)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
