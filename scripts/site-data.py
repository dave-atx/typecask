#!/usr/bin/env python3
"""Readies a release's catalog, previews and licenses for the site, once site-catalog.sh has put them in site/.

    scripts/site-data.py [--tags families.csv] [--measures fontdata.json]

- Each preview is renamed by what's in it, HASH.ttf, and the catalog's previewFile follows, so a browser can
  keep it for good (site/static/_headers). The app's own names stay the same from one release to the next, so
  under those a browser had to ask about every preview on every page.
- Each preview is made one that Chrome and Firefox take (for_browsers), as the app's Core Text already does.
- A cask with no popularity rank gets UNRANKED, which sorts it last, as the app does. Hugo sorts a missing
  value first. _partials/rank.html shows no number for it.
- A link in a description that isn't a whole address is made one, as build-catalog.py's web_link() does: the
  catalogs of releases up to 1.2.1 have a few.
- Each cask gets its license's name and what it allows in a line (licenseName, licenseSummary), from
  license_policy.py. One under the plain OFL gets its copyright lines too, and its own copy of the license goes
  in static/licenses/text/, since the page links the OFL rather than repeating it 2,000 times.
- A cask whose Nerd Font is in Homebrew gets it as nerdCask.
- Each cask gets the line its share card is drawn with (cardLine), unless Hugo would draw it wrong.
- Each cask gets tags, from google/fonts' scores of its families (TAGS), and bands, from what font-data.py measured
  of its regular style (BANDS). data/filters.json lists the filters the catalog page offers.
"""

import argparse
import csv
import hashlib
import itertools
import json
import re
import shutil
import struct
import unicodedata
import urllib.parse
from pathlib import Path

import license_policy

SITE = Path(__file__).resolve().parent.parent / "site"
CATALOG = SITE / "data" / "catalog.json"
FILTERS = SITE / "data" / "filters.json"
PREVIEWS = SITE / "static" / "p"
LICENSES = SITE / "licenses"
LICENSE_TEXTS = SITE / "static" / "licenses" / "text"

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


FREE = "free to use, including commercially, and to share with its license"
# What people call each license license_policy.py knows, and what it allows, for someone about to download. A
# license with no line here shows its name alone: one nobody has summed up isn't guessed at.
SUMMARIES = {
    "OFL-1.1": ("SIL Open Font License 1.1", FREE),
    "OFL-1.0": ("SIL Open Font License 1.0", FREE),
    "Apache-2.0": ("Apache License 2.0", FREE),
    "MIT": ("MIT License", FREE),
    "BSD-2-Clause": ("BSD 2-Clause License", FREE),
    "BSD-3-Clause": ("BSD 3-Clause License", FREE),
    "Bitstream-Vera": ("Bitstream Vera license", FREE),
    "Ubuntu-font-1.0": ("Ubuntu Font Licence 1.0", FREE),
    "IPA": ("IPA Font License 1.0", FREE),
    "CC-BY-4.0": ("Creative Commons BY 4.0", "free to use, including commercially, and to share with credit"),
    "CC-BY-SA-4.0": (
        "Creative Commons BY-SA 4.0",
        "free to use, including commercially, and to share with credit under the same license",
    ),
    "CC-BY-NC-3.0": ("Creative Commons BY-NC 3.0", "for personal use only, since it doesn't allow commercial use"),
    "GPL-2.0-only": ("GNU General Public License 2", None),
    "GPL-2.0-or-later": ("GNU General Public License 2 or later", FREE),
    "LGPL-2.1-only": ("GNU Lesser General Public License 2.1", FREE),
    "mplus": ("M+ Fonts license", FREE),
}

# The catalog page's tags: each id, its label, its group, and the google/fonts tags that earn it, with the score
# out of 100 a family needs in any of them. Chosen by looking at what falls either side of the cutoff.
TAGS = [
    ("geometric", "Geometric", "Shape", {"/Sans/Geometric": 60, "/Slab/Geometric": 60}),
    ("humanist", "Humanist", "Shape", {"/Sans/Humanist": 70, "/Slab/Humanist": 60}),
    ("grotesque", "Grotesque", "Shape", {"/Sans/Grotesque": 60, "/Sans/Neo Grotesque": 60}),
    ("rounded", "Rounded", "Shape", {"/Sans/Rounded": 60}),
    ("slab", "Slab", "Shape", {"/Slab/Geometric": 50, "/Slab/Humanist": 50, "/Slab/Clarendon": 50}),
    ("old-style", "Old style", "Shape", {"/Serif/Old Style Garalde": 60, "/Serif/Humanist Venetian": 60}),
    ("transitional", "Transitional", "Shape", {"/Serif/Transitional": 60}),
    ("didone", "Didone", "Shape", {"/Serif/Didone": 60, "/Serif/Modern": 60, "/Serif/Fat Face": 60}),
    ("formal-script", "Formal script", "Shape", {"/Script/Formal": 60}),
    ("casual-script", "Casual script", "Shape", {"/Script/Informal": 80}),
    ("brush", "Brush", "Look", {"/Theme/Brush": 60}),
    ("pixel", "Pixel", "Look", {"/Theme/Pixel": 60}),
    ("techno", "Techno", "Look", {"/Theme/Techno": 60}),
    ("blackletter", "Blackletter", "Look", {"/Theme/Blackletter": 50, "/Theme/Medieval": 60}),
    ("stencil", "Stencil", "Look", {"/Theme/Stencil": 60}),
    ("wood-type", "Wood type", "Look", {"/Theme/Woodtype": 60, "/Theme/Tuscan": 50}),
    ("art-deco", "Art Deco", "Look", {"/Theme/Art Deco": 50, "/Theme/Art Nouveau": 50}),
    ("distressed", "Distressed", "Look", {"/Theme/Distressed": 60}),
    ("outlined", "Inline and shaded", "Look", {"/Theme/Inline": 50, "/Theme/Shaded": 50}),
    ("calm", "Calm", "Feeling", {"/Expressive/Calm": 85}),
    ("business", "Business", "Feeling", {"/Expressive/Business": 85}),
    ("playful", "Playful", "Feeling", {"/Expressive/Playful": 60}),
    ("cute", "Cute", "Feeling", {"/Expressive/Cute": 55}),
    ("childlike", "Childlike", "Feeling", {"/Expressive/Childlike": 75}),
    ("fancy", "Fancy", "Feeling", {"/Expressive/Fancy": 60, "/Expressive/Sophisticated": 60}),
    ("vintage", "Vintage", "Feeling", {"/Expressive/Vintage": 80}),
    ("futuristic", "Futuristic", "Feeling", {"/Expressive/Futuristic": 70}),
    ("loud", "Loud", "Feeling", {"/Expressive/Loud": 80}),
    ("rugged", "Rugged", "Feeling", {"/Expressive/Rugged": 75}),
]

# The catalog page's measured filters: each id, its label, and its bands, as an id, a label, what it's called away from
# the others, and where it ends. They're of the regular style, the one the page shows. Chosen by looking at what falls
# either side of each end.
BANDS = [
    (
        "weight",
        "Weight",
        [
            ("light", "Light", "Light weight", 0.064),
            ("regular", "Regular", "Regular weight", 0.112),
            ("bold", "Bold", "Bold", 0.155),
            ("heavy", "Heavy", "Heavy", None),
        ],
    ),
    (
        "width",
        "Width",
        [
            ("condensed", "Condensed", "Condensed", 0.8),
            ("narrow", "Narrow", "Narrow", 0.92),
            ("medium", "Medium", "Medium width", 1.12),
            ("wide", "Wide", "Wide", 1.25),
            ("extended", "Extra wide", "Extra wide", None),
        ],
    ),
    (
        "xheight",
        "Lowercase height",
        [
            ("small", "Small", "Small lowercase", 0.46),
            ("medium", "Medium", "Medium lowercase", 0.54),
            ("large", "Large", "Large lowercase", None),
        ],
    ),
    (
        "contrast",
        "Contrast between thick and thin strokes",
        [
            ("low", "Low", "Low contrast", 1.35),
            ("medium", "Medium", "Medium contrast", 2.2),
            ("high", "High", "High contrast", 4),
            ("extreme", "Extreme", "Extreme contrast", None),
        ],
    ),
]
# Looks whose strokes are broken up or drawn as outlines, so their thickness isn't the letters'.
UNEVEN = {"outlined", "distressed", "brush"}

# Fields the catalog already has, as filters: each id, its label, and the field.
COLLECTIONS = [
    ("nerd", "Nerd Fonts", "glyphs"),
    ("ligatures", "Coding ligatures", "ligatures"),
    ("legible", "Made for legibility", "legible"),
    ("symbols", "Symbols", "symbols"),
    ("holidays", "Holidays", "holidays"),
]

# Writing systems to filter by, by ISO 15924 code. The rest have a font or two apiece, which search finds.
SCRIPTS = {
    "Latn": "Latin",
    "Cyrl": "Cyrillic",
    "Grek": "Greek",
    "Arab": "Arabic",
    "Armn": "Armenian",
    "Beng": "Bengali",
    "Cans": "Canadian Aboriginal",
    "Cher": "Cherokee",
    "Hans": "Chinese, simplified",
    "Hant": "Chinese, traditional",
    "Deva": "Devanagari",
    "Ethi": "Ethiopic",
    "Geor": "Georgian",
    "Gujr": "Gujarati",
    "Guru": "Gurmukhi",
    "Hebr": "Hebrew",
    "Jpan": "Japanese",
    "Knda": "Kannada",
    "Khmr": "Khmer",
    "Kore": "Korean",
    "Laoo": "Lao",
    "Mlym": "Malayalam",
    "Mymr": "Myanmar",
    "Orya": "Odia",
    "Sinh": "Sinhala",
    "Syrc": "Syriac",
    "Taml": "Tamil",
    "Telu": "Telugu",
    "Thai": "Thai",
    "Tibt": "Tibetan",
}

# Words people search by, for the filter each means. A filter's own label works too.
ALIASES = {
    "monospace": "style:monospaced",
    "monospaced": "style:monospaced",
    "mono": "style:monospaced",
    "coding": "style:monospaced",
    "code": "style:monospaced",
    "sans": "style:sansSerif",
    "serif": "style:serif",
    "script": "style:handwriting",
    "handwritten": "style:handwriting",
    "cursive": "style:handwriting",
    "dyslexia": "has:legible",
    "legible": "has:legible",
    "readable": "has:legible",
    "ligatures": "has:ligatures",
    "nerd": "has:nerd",
    "icons": "has:symbols",
    "gothic": "tag:blackletter",
    "medieval": "tag:blackletter",
    "western": "tag:wood-type",
    "cowboy": "tag:wood-type",
    "retro": "tag:vintage",
    "bitmap": "tag:pixel",
    "8-bit": "tag:pixel",
    "elegant": "tag:fancy",
    "kids": "tag:childlike",
    "fun": "tag:playful",
    "deco": "tag:art-deco",
    "chinese": "script:Hans",
    "light": "weight:light",
    "thin": "weight:light",
    "bold": "weight:bold",
    "heavy": "weight:heavy",
    "black": "weight:heavy",
    "condensed": "width:condensed",
    "compressed": "width:condensed",
    "narrow": "width:narrow",
    "wide": "width:wide",
    "extended": "width:extended",
    "expanded": "width:extended",
    "high contrast": "contrast:high",
    "low contrast": "contrast:low",
}


# Scripts that need no shaping, and read left to right: Hugo sets a line one character after another, each with the
# glyph the font maps it to.
UNSHAPED = {
    *("LATIN", "GREEK", "CYRILLIC", "ARMENIAN", "GEORGIAN", "ETHIOPIC", "CHEROKEE", "CANADIAN"),
    *("CJK", "HIRAGANA", "KATAKANA", "KATAKANA-HIRAGANA", "HANGUL", "BOPOMOFO"),
}
CARD_LINE = "The quick brown fox jumps over the lazy dog"


def card_line(cask, sample, preview):
    """The first of the font's sample lines its share card can show, or None."""
    tables = struct.unpack(">H", preview[4:6])[0]
    names = {preview[12 + 16 * i : 16 + 16 * i] for i in range(tables)}
    # Hugo reads TrueType and CFF outlines, not a variable CFF font's, and no color or bitmap glyphs.
    if not names & {b"glyf", b"CFF "} or names & {b"COLR", b"CBDT", b"sbix", b"SVG "}:
        return None
    for line in (cask.get("sample") or sample).split("\n"):
        letters = [c for c in line if unicodedata.category(c)[0] in "LM"]
        if all(unicodedata.name(c, "?").split()[0] in UNSHAPED for c in letters):
            return CARD_LINE if line.startswith(CARD_LINE) else line
    return None


def license_line(name):
    """The license's name as people write it, and what it allows or None, from one of license_policy.py's names,
    which join two licenses with AND, or with OR where either will do."""
    parts = re.split(r" (AND|OR) ", name)
    known = [SUMMARIES.get(part, (part, None)) for part in parts[::2]]
    joiner = f" {parts[1].lower()} " if len(parts) > 1 else ""
    summaries = {summary for _, summary in known}
    return joiner.join(label for label, _ in known), summaries.pop() if len(summaries) == 1 else None


def copyright_lines(text):
    """The lines before the OFL's body that say whose the font is."""
    head = license_policy.OFL_BODY.split(text)[0]
    lines = [re.sub(r"\s+", " ", line).strip() for line in head.splitlines()]
    return [line for line in lines if re.search(r"copyright|©|\(c\)|reserved font name", line, re.IGNORECASE)]


def add_licenses(casks):
    shutil.rmtree(LICENSE_TEXTS, ignore_errors=True)
    LICENSE_TEXTS.mkdir(parents=True)
    for cask in casks:
        path = LICENSES / f"{cask['token']}.txt"
        if not path.is_file():
            continue
        text = path.read_text(encoding="utf-8")
        name = license_policy.judge(cask["token"], text).license
        if not name:
            continue
        cask["licenseName"], summary = license_line(name)
        if summary:
            cask["licenseSummary"] = summary
        if license_policy.noncommercial(cask["token"]):
            cask["personalUse"] = True
        if license_policy.is_plain_ofl(text) and (lines := copyright_lines(text)):
            cask["copyright"] = lines
            shutil.copyfile(path, LICENSE_TEXTS / f"{slug_of(cask['token'])}.txt")


def slug_of(token):
    """As site/layouts/_partials/cask-slug.html makes it."""
    return token.removeprefix("font-").replace("+", "-plus")


def add_tags(casks, scores_path):
    """Gives each cask its tags, and a Nerd Font its original's: it's the same design with icons added."""
    scores = {}
    with scores_path.open(encoding="utf-8", newline="") as file:
        for family, location, tag, score in csv.reader(file):
            # A row naming a place on the family's axes scores one instance, not the family.
            if not location:
                scores.setdefault(family, {})[tag] = float(score or 0)
    by_token = {cask["token"]: cask for cask in casks}
    for cask in casks:
        family = scores.get(cask.get("googleFamily"), {})
        tags = [tag for tag, _, _, needs in TAGS if any(family.get(name, 0) >= least for name, least in needs.items())]
        if tags:
            cask["tags"] = tags
    for cask in casks:
        patched = by_token.get(cask.get("nerdFont"))
        if patched and cask.get("tags"):
            patched.setdefault("tags", cask["tags"])


def measured(cask, measures):
    """What BANDS go by, leaving out what a font's letters don't tell."""
    x_height, cap_height = measures["xHeight"], measures["capHeight"]
    values = {"width": measures["width"]}
    # With no lowercase, or small capitals for one, there's no lowercase height to speak of.
    if x_height < cap_height * 0.9:
        values["xheight"] = x_height
    # A pen's strokes cross where they're measured, and a contrast under 0.7 means something else was measured too.
    contrast = measures["contrast"]
    if cask["style"] != "handwriting" and contrast and contrast >= 0.7 and not UNEVEN & set(cask.get("tags", ())):
        values["contrast"] = contrast
        # A small capital N has a thin upright where an n has a stem.
        if not (
            re.search(r"-(sc|titling|unicase)(-|$)", cask["token"]) or (x_height > cap_height * 0.8 and contrast > 1.6)
        ):
            # As a part of the type size, so fonts set at one size compare as they look.
            values["weight"] = measures["weight"] * x_height
    return values


def add_bands(casks, data):
    """Gives each cask its band in each of BANDS, as "width:condensed"."""
    for cask in casks:
        measures = data.get(cask["token"], {}).get("measures")
        if not measures:
            continue
        values = measured(cask, measures)
        cask["bands"] = [
            f"{kind}:{next(band for band, _, _, end in bands if end is None or values[kind] < end)}"
            for kind, _, bands in BANDS
            if kind in values
        ]


def add_nerd_commands(casks):
    """nerdCask, a font's Nerd Font if Homebrew has it, for the command its page offers."""
    brewed = {cask["token"] for cask in casks if cask.get("homebrew", True)}
    for cask in casks:
        if cask.get("nerdFont") in brewed:
            cask["nerdCask"] = cask["nerdFont"]


def filters(casks):
    """What the catalog page offers, each only if some font has it."""
    tags = [
        {"id": tag, "label": label, "group": group, "count": sum(tag in cask.get("tags", ()) for cask in casks)}
        for tag, label, group, _ in TAGS
    ]
    collections = [
        {"id": name, "label": label, "count": sum(bool(cask.get(field)) for cask in casks)}
        for name, label, field in COLLECTIONS
    ]
    scripts = [
        {"id": code, "label": label, "count": sum(code in cask.get("scripts", ()) for cask in casks)}
        for code, label in SCRIPTS.items()
    ]
    bands = [
        {
            "id": kind,
            "label": label,
            "bands": [
                {
                    "id": f"{kind}:{band}",
                    "label": name,
                    "count": sum(f"{kind}:{band}" in cask.get("bands", ()) for cask in casks),
                }
                for band, name, alone, _ in options
            ],
        }
        for kind, label, options in BANDS
    ]
    bands = [item for item in bands if any(band["count"] for band in item["bands"])]
    words = {label.lower(): f"tag:{tag}" for tag, label, _, _ in TAGS}
    words |= {label.lower(): f"script:{code}" for code, label in SCRIPTS.items() if "," not in label}
    kept = {f"tag:{item['id']}" for item in tags if item["count"]} | {f"has:{name}" for name, _, _ in COLLECTIONS}
    kept |= {f"script:{item['id']}" for item in scripts if item["count"]}
    kept |= {band["id"] for item in bands for band in item["bands"] if band["count"]}
    words = {
        word: target for word, target in (words | ALIASES).items() if target in kept or target.startswith("style:")
    }
    return {
        "tags": [item for item in tags if item["count"]],
        "measures": bands,
        "collections": [item for item in collections if item["count"]],
        "scripts": [item for item in scripts if item["count"]],
        "words": dict(sorted(words.items())),
    }


def whole_link(match):
    href = match[1]
    if re.match(r"[\w-]+(\.[\w-]+)+/", href):
        href = f"https://{href}"
    return f"]({urllib.parse.urljoin('https://fonts.google.com/', href)})"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--tags", type=Path, help="google/fonts' tags/all/families.csv; without it, no cask has tags")
    parser.add_argument("--measures", type=Path, help="font-data.py's manifest; without it, no cask has bands")
    arguments = parser.parse_args()
    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    casks = catalog["casks"]
    names = {}
    for path in sorted(PREVIEWS.iterdir()):
        font = path.read_bytes()
        if (fixed := for_browsers(font)) != font:
            path.write_bytes(fixed)
        names[path.name] = hashlib.sha256(fixed).hexdigest()[:16] + path.suffix
        path.rename(PREVIEWS / names[path.name])
    for cask in casks:
        cask["previewFile"] = names[cask["previewFile"]]
        if line := card_line(cask, catalog["sampleText"], (PREVIEWS / cask["previewFile"]).read_bytes()):
            cask["cardLine"] = line
        cask.setdefault("popularity", UNRANKED)
        if description := cask.get("description"):
            cask["description"] = re.sub(r"\]\(([^()\s]+)\)", whole_link, description)
    add_licenses(casks)
    add_nerd_commands(casks)
    if arguments.tags:
        add_tags(casks, arguments.tags)
    if arguments.measures:
        add_bands(casks, json.loads(arguments.measures.read_text(encoding="utf-8")).get("casks", {}))
    CATALOG.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    FILTERS.write_text(json.dumps(filters(casks), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
