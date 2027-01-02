#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = ["fonttools==4.67.0", "brotli==1.2.0", "freetype-py==2.5.1", "numpy==2.3.4", "boto3==1.40.70"]
# ///
"""Reads what's in a fonts release's families, for the site: every style's names, and how the letters look.

    uv run --script scripts/font-data.py build --tag fonts-YYYYMMDD-N --catalog Typecask/Catalog.json OUT

It reads the families scripts/family-zips.py published, every style of each, from downloads.typecask.app. A family
too large for a zip is read from its web fonts instead, so only the styles the app ships. Each cask gets:

    styles      each style's name, weight, width and italic, the PostScript name a PDF has for it, and the family
                names a document has: Word saves "Open Sans SemiBold", Pages "Open Sans" and a style
    axes        a variable font's sliders
    features    its OpenType feature tags
    featureNames  what its designer calls its stylistic sets and character variants, by tag, where they say
    languages   those whose every letter it has, as the app works them out, from Typecask/Languages.json
    characters  how many characters it maps
    measures    of its regular face: x-height and cap height as parts of the em, and width, weight, contrast and
                slant as parts of the x-height, so a font drawn small on its em compares with one drawn large
    similar     the casks whose letters look most like its own, nearest first

The looks come from each letter drawn at one x-height, 24 by 32 pixels, which is what similar compares. They're
kept with the cask's cache entry, not in the manifest: an app that matches letters in a picture can start from them.

Everything about a cask is filed under a hash of its files, as cache/KEY.json, so a later run reads only what
changed. similar depends on every cask, so each run works it out afresh. With R2's credentials the cache and
manifests/v1/TAG.json go under data/ in R2_DOWNLOADS_BUCKET; without, they stay in OUT.
"""

import argparse
import base64
import hashlib
import io
import json
import logging
import os
import re
import string
import sys
import tempfile
import time
import urllib.request
import zipfile
import zlib
from concurrent.futures import ProcessPoolExecutor, as_completed
from pathlib import Path

import freetype
import numpy
import r2
from fontTools import subset
from fontTools.ttLib import TTCollection, TTFont

logging.getLogger("fontTools").setLevel(logging.ERROR)

# Bump when a cask's entry changes, so cached ones are read again.
FORMAT = 2
ROOT = Path(__file__).resolve().parent.parent
DOWNLOADS = "https://downloads.typecask.app/"
WEB_FONTS = "https://fonts.typecask.app/"
FONT_SUFFIXES = (".ttf", ".otf", ".ttc", ".otc", ".woff2")
MAX_FAILURES = 25
LETTERS = string.ascii_lowercase + string.ascii_uppercase + string.digits
# Each letter is drawn on twice this and halved, with the x-height 24 of its 64 rows.
WIDTH, HEIGHT = 24, 32
X_HEIGHT, BASELINE = 24, 44
SIMILAR = 12
# Letters nearer than this, where 1 is the middle of all the gaps, are the same drawings.
SAME = 0.08


def fetch(url):
    request = urllib.request.Request(url, headers={"User-Agent": "typecask-font-data"})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(request, timeout=120) as response:
                return response.read()
        except OSError:
            if attempt == 3:
                raise
            time.sleep(2**attempt)


def name_of(font, *ids):
    for number in ids:
        if value := font["name"].getDebugName(number):
            return value.strip()
    return ""


def joined(*parts):
    return " ".join(part for part in parts if part)


def styles_of(font):
    """Each style in one face, a variable font's named ones included."""
    os2 = font.get("OS/2")
    weight, width = (os2.usWeightClass, os2.usWidthClass) if os2 else (400, 5)
    family, style = name_of(font, 16, 1), name_of(font, 17, 2) or "Regular"
    italic = bool(os2 and os2.fsSelection & 1) or bool(re.search("italic|oblique", style, re.IGNORECASE))
    base = {"family": family, "width": width, "italic": italic}
    found = []
    if "fvar" in font:
        prefix = name_of(font, 25) or re.sub("[^A-Za-z0-9]", "", family)
        for instance in font["fvar"].instances:
            if not (name := name_of(font, instance.subfamilyNameID)):
                continue
            plain = re.sub(r"\s*(Regular|Italic)$", "", name)
            ps_id = instance.postscriptNameID
            found.append(
                base
                | {
                    "name": name,
                    "weight": round(instance.coordinates.get("wght", weight)),
                    "postScript": (name_of(font, ps_id) if ps_id not in (None, 0xFFFF) else "")
                    or f"{prefix}-{re.sub('[^A-Za-z0-9]', '', name)}",
                    "names": {family, joined(family, plain), joined(family, name)},
                }
            )
    if not found:
        names = {family, name_of(font, 1), name_of(font, 4), joined(family, style)}
        found.append(base | {"name": style, "weight": weight, "postScript": name_of(font, 6), "names": names})
    return [style | {"names": sorted(name for name in style["names"] if name)} for style in found]


def axes_of(font):
    if "fvar" not in font:
        return []
    return [
        {
            "tag": axis.axisTag,
            "name": name_of(font, axis.axisNameID) or axis.axisTag,
            "min": axis.minValue,
            "default": axis.defaultValue,
            "max": axis.maxValue,
        }
        for axis in font["fvar"].axes
        if not axis.flags & 1
    ]


def features_of(font):
    tags = set()
    for table in ("GSUB", "GPOS"):
        if table in font and (listed := font[table].table.FeatureList):
            tags |= {record.FeatureTag for record in listed.FeatureRecord}
    return sorted(tags)


def feature_names_of(font):
    """What the designer named the numbered features, as the font has it."""
    named = {}
    if "GSUB" not in font or not (listed := font["GSUB"].table.FeatureList):
        return named
    for record in listed.FeatureRecord:
        tag, details = record.FeatureTag, record.Feature.FeatureParams
        if tag in named or not details or not re.fullmatch(r"(ss|cv)\d\d", tag):
            continue
        number = getattr(details, "UINameID" if tag.startswith("ss") else "FeatUILabelNameID", 0)
        name = " ".join(name_of(font, number).split()) if number else ""
        if name:
            named[tag] = name
    return named


def telling(names):
    """The names that say something, without what repeats the tag: Monaspace has "SS01: Equal Symbols", and Cormorant
    only a font editor's "Name:"."""
    bare = {tag: re.sub(rf"^({tag}\s*[:.-]|name\s*:)\s*", "", name, flags=re.IGNORECASE) for tag, name in names.items()}
    numbered = re.compile(r"(stylistic set|character variant|ss|cv|set)?[\s#-]*\d*", re.IGNORECASE)
    return {tag: name for tag, name in bare.items() if not numbered.fullmatch(name)}


class Drawn:
    """One face's letters, drawn at one x-height."""

    def __init__(self, data, number, axes):
        self.face = freetype.Face(io.BytesIO(data), index=number)
        if axes:
            # Hidden axes are in the face's own list and not in ours, so each is set by its tag.
            values = []
            for axis in self.face.get_variation_info().axes:
                regular = 400 if axis.tag == "wght" else axis.default
                values.append(min(max(regular, axis.minimum), axis.maximum))
            self.face.set_var_design_coords(values)
        self.em = self.face.units_per_EM
        # The height of x, or of a font without one, what it would be for its H.
        self.x_height = self.top("x") or self.top("H") * 0.7
        self.cap_height = self.top("H")

    def outline(self, letter):
        if not self.face.get_char_index(letter):
            return None
        self.face.load_char(letter, freetype.FT_LOAD_NO_SCALE | freetype.FT_LOAD_NO_BITMAP)
        return self.face.glyph

    def top(self, letter):
        glyph = self.outline(letter)
        return max((y for _, y in glyph.outline.points), default=0) if glyph else 0

    def advance(self, letter):
        glyph = self.outline(letter)
        return glyph.advance.x if glyph else 0

    def bitmap(self, letter, scale=1):
        """The letter's ink and the row its baseline is under, or None for one it hasn't got."""
        if not self.face.get_char_index(letter):
            return None
        self.face.set_char_size(round(X_HEIGHT * scale * self.em / self.x_height * 64))
        self.face.load_char(letter, freetype.FT_LOAD_RENDER | freetype.FT_LOAD_NO_HINTING | freetype.FT_LOAD_NO_BITMAP)
        bitmap = self.face.glyph.bitmap
        if not bitmap.width or not bitmap.rows:
            return None
        ink = numpy.array(bitmap.buffer, dtype=numpy.uint8).reshape(bitmap.rows, bitmap.pitch)[:, : bitmap.width]
        return ink, self.face.glyph.bitmap_top

    def letter(self, letter):
        """The letter on a WIDTH by HEIGHT canvas, its middle in the middle, or None."""
        if not (drawn := self.bitmap(letter)):
            return None
        ink, top = drawn
        canvas = numpy.zeros((HEIGHT * 2, WIDTH * 2), dtype=numpy.float32)
        y, x = BASELINE - top, WIDTH - ink.shape[1] // 2
        rows = slice(max(y, 0), min(y + ink.shape[0], HEIGHT * 2))
        columns = slice(max(x, 0), min(x + ink.shape[1], WIDTH * 2))
        if rows.start >= rows.stop or columns.start >= columns.stop:
            return None
        canvas[rows, columns] = ink[rows.start - y : rows.stop - y, columns.start - x : columns.stop - x]
        return canvas.reshape(HEIGHT, 2, WIDTH, 2).mean(axis=(1, 3)).round().astype(numpy.uint8)

    def measures(self):
        """None for a font without the letters they're measured from."""
        scale = 8
        n, o, stem = self.bitmap("n", scale), self.bitmap("o", scale), self.bitmap("l", scale)
        if not (n and o and stem):
            return None
        unit = X_HEIGHT * scale

        def run(line):
            """The first stroke the line crosses, in pixels."""
            inked = numpy.flatnonzero(line > 127)
            if not len(inked):
                return 0
            gaps = numpy.flatnonzero(numpy.diff(inked) > 1)
            return int(gaps[0]) + 1 if len(gaps) else len(inked)

        ink, _ = n
        weight = run(ink[ink.shape[0] // 2])
        ink, _ = o
        side, over = run(ink[ink.shape[0] // 2]), run(ink[:, ink.shape[1] // 2])
        ink, _ = stem
        # How far the middle of an l moves from a quarter of the way up to three quarters.
        middles = [numpy.flatnonzero(ink[ink.shape[0] * at // 4] > 127) for at in (1, 3)]
        slant = 0.0
        if all(len(middle) for middle in middles):
            slant = float(middles[0].mean() - middles[1].mean()) / (ink.shape[0] / 2)
        advances = [advance for letter in string.ascii_lowercase if (advance := self.advance(letter))]
        return {
            "xHeight": round(self.x_height / self.em, 3),
            "capHeight": round(self.cap_height / self.em, 3),
            "width": round(sum(advances) / len(advances) / self.x_height, 3),
            "weight": round(weight / unit, 3),
            "contrast": round(side / over, 2) if over else None,
            "slant": round(slant, 2),
        }


def read(data, suffix):
    """Each face in a file, as its number and the font."""
    if suffix in (".ttc", ".otc"):
        yield from enumerate(TTCollection(io.BytesIO(data), lazy=True).fonts)
    else:
        yield 0, TTFont(io.BytesIO(data), lazy=True)


def files_of(job):
    """The family's font files, one at a time, by name and bytes."""
    if "zip" in job:
        with tempfile.TemporaryFile() as kept:
            kept.write(fetch(DOWNLOADS + job["zip"]))
            with zipfile.ZipFile(kept) as opened:
                for name in sorted(opened.namelist()):
                    if Path(name).suffix.lower() in FONT_SUFFIXES:
                        yield name, opened.read(name)
    else:
        for name in job["web"]:
            yield name, fetch(WEB_FONTS + name)


def read_cask(job):
    """The cask's entry, or the error it hit."""
    try:
        return job["token"], describe(job), None
    except Exception as error:  # noqa: BLE001 - any font can break any way; the run reports it and goes on
        return job["token"], None, f"{type(error).__name__}: {error}"


def describe(job):
    styles, axes, features, named, best = [], {}, set(), {}, None
    for file, data in files_of(job):
        suffix = Path(file).suffix.lower()
        for number, font in read(data, suffix):
            found = styles_of(font)
            styles += found
            for axis in axes_of(font):
                axes.setdefault(axis["tag"], axis)
            features |= set(features_of(font))
            for tag, name in feature_names_of(font).items():
                named.setdefault(tag, name)
            # The app's own primary face where the family has it, else the upright face nearest regular.
            primary = job["primary"] in {style["postScript"] for style in found} | {name_of(font, 6)}
            near = min((s["italic"], abs(s["width"] - 5), abs(s["weight"] - 400)) for s in found)
            order = (near[0], near[1], near[2], not primary, file, number)
            if best is None or order < best[0]:
                best = (order, data, suffix, number)
    if not best:
        raise ValueError("no fonts in it")
    _, data, suffix, number = best
    font = dict(read(data, suffix))[number]
    covered = set(font.getBestCmap() or {})
    if suffix == ".woff2":
        # FreeType's wheel can't read WOFF2. Only the letters are unpacked: a Nerd Font's 10,000 icons take minutes.
        cut = subset.Subsetter(subset.Options(layout_features=[], notdef_outline=True))
        cut.populate(text=LETTERS)
        cut.subset(font)
        font.flavor = None
        plain = io.BytesIO()
        font.save(plain)
        data, number = plain.getvalue(), 0
    languages = json.loads((ROOT / "Typecask" / "Languages.json").read_text())["languages"]
    unique = {json.dumps(style, sort_keys=True): style for style in styles}
    entry = {
        "styles": sorted(
            unique.values(),
            key=lambda s: (
                s["family"],
                abs(s["width"] - 5),
                s["width"],
                s["italic"],
                s["weight"],
                s["name"],
                s["postScript"],
            ),
        ),
        "axes": [axes[tag] for tag in sorted(axes)],
        "features": sorted(features),
        "featureNames": named,
        "languages": sorted(code for code, letters in languages.items() if covered.issuperset(map(ord, letters))),
        "characters": len(covered),
        "measures": None,
    }
    shapes = []
    if covered.issuperset(map(ord, "xHn")):
        try:
            drawn = Drawn(data, number, "fvar" in font)
            entry["measures"] = drawn.measures()
            shapes = [drawn.letter(letter) for letter in LETTERS]
        except Exception as error:  # noqa: BLE001 - its names are still worth having
            print(f"{job['token']}: can't be drawn ({type(error).__name__}: {error})", flush=True)
            entry["measures"], shapes = None, []
    if shapes:
        blank = numpy.zeros((HEIGHT, WIDTH), dtype=numpy.uint8)
        pixels = numpy.stack([blank if shape is None else shape for shape in shapes]).tobytes()
        entry["shapes"] = base64.b64encode(zlib.compress(pixels, 9)).decode()
        entry["missing"] = "".join(letter for letter, shape in zip(LETTERS, shapes, strict=True) if shape is None)
    return entry


def shapes_of(entry):
    """The letters as an array, one row of pixels each, or None for a font without most of them."""
    if "shapes" not in entry or len(entry["missing"]) > len(LETTERS) // 3:
        return None
    pixels = numpy.frombuffer(zlib.decompress(base64.b64decode(entry["shapes"])), dtype=numpy.uint8)
    return pixels.reshape(len(LETTERS), -1).astype(numpy.float32) / 255


def similar(entries, casks):
    """For each cask, the others that look most like it. Two fonts are as far apart as their letters are, on average
    and after blurring, which forgives a pixel's shift, plus what differs of weight, width, contrast, slant, style and
    script. A font is never given its own Nerd Font, nor one with the same letters under another name."""
    drawn = {token: shapes for token, entry in sorted(entries.items()) if (shapes := shapes_of(entry)) is not None}
    tokens = [token for token in drawn if entries[token]["measures"]]
    if len(tokens) < 2:
        return {}
    size = len(tokens)
    looks = numpy.stack([blurred(drawn[token]) for token in tokens]).reshape(size, -1)
    squares = (looks**2).sum(axis=1)
    gaps = numpy.maximum(squares[:, None] + squares[None, :] - 2 * looks @ looks.T, 0)
    letters = numpy.sqrt(gaps / numpy.median(gaps[gaps > 0]))
    gaps = letters.copy()
    for field, weight in (("weight", 0.35), ("width", 0.35), ("contrast", 0.15), ("slant", 0.25)):
        values = numpy.array([entries[token]["measures"][field] or 1 for token in tokens], dtype=numpy.float32)
        low, high = numpy.percentile(values, (5, 95))
        values = numpy.clip((values - low) / ((high - low) or 1), 0, 1)
        gaps += weight * numpy.abs(values[:, None] - values[None, :])
    styles = numpy.array([casks[token]["style"] for token in tokens])
    gaps += 0.25 * (styles[:, None] != styles[None, :])
    finer = [set(casks[token].get("finerStyles", ())) for token in tokens]
    gaps -= 0.1 * numpy.array([[bool(mine & theirs) for theirs in finer] for mine in finer])
    scripts = numpy.array([casks[token].get("script", "") for token in tokens])
    gaps += 0.15 * (scripts[:, None] != scripts[None, :])
    # A plain font is near everything, and would be on every list. Counting a gap against how near each of the two is to
    # its own nearest evens that out.
    numpy.fill_diagonal(gaps, numpy.inf)
    near = numpy.sort(gaps, axis=1)[:, :10].mean(axis=1)
    gaps -= (near[:, None] + near[None, :]) / 2
    stems = [stem(casks[token]["name"]) for token in tokens]
    ranks = [casks[token].get("popularity", 99999) for token in tokens]
    found = {}
    for index, token in enumerate(tokens):
        row = gaps[index]
        picked = []
        for other in sorted(range(size), key=lambda at: (round(float(row[at]), 3), ranks[at], tokens[at])):
            if other == index or stems[other] in {stems[at] for at in (index, *picked)}:
                continue
            # The same Latin letters in another family, as Noto's and Hind's scripts have.
            if min(letters[other, at] for at in (index, *picked)) < SAME:
                continue
            picked.append(other)
            if len(picked) == SIMILAR:
                break
        found[token] = [tokens[at] for at in picked]
    return found


def stem(name):
    """What a family and its variants share: Maple for Maple Mono NF, and Fira Code for its Nerd Font. A short first
    word needs the next: Red Hat, Open Sans. Noto is one family however long its name."""
    original = re.search(r"Nerd Font.*\((.+)\)$", name)
    words = (original[1] if original else name).split()
    variants = {"nerd", "font", "nf", "mono", "display", "text", "condensed", "semi", "extra", "expanded", "narrow"}
    kept = [word.casefold() for word in words if word.casefold() not in variants] or [name.casefold()]
    return " ".join(kept[: 2 if len(kept[0]) < 5 and kept[0] != "noto" else 1])


def blurred(letters):
    image = letters.reshape(-1, HEIGHT, WIDTH)
    padded = numpy.pad(image, ((0, 0), (1, 1), (1, 1)))
    total = sum(padded[:, 1 + y : 1 + y + HEIGHT, 1 + x : 1 + x + WIDTH] for y in (-1, 0, 1) for x in (-1, 0, 1))
    return (total / 9).reshape(len(image), -1)


class Store:
    """data/ in the downloads' bucket, or just OUT without credentials."""

    def __init__(self, out):
        self.out = out
        self.bucket = os.environ.get("R2_DOWNLOADS_BUCKET", "typecask-downloads")
        self.client = r2.connect(self.bucket)
        self.stored = set(r2.sizes(self.client, self.bucket, "data/cache/")) if self.client else set()

    def cached(self, key):
        path = self.out / f"cache/{key}.json"
        if path.is_file():
            return json.loads(path.read_text())
        if f"data/cache/{key}.json" in self.stored:
            return json.loads(self.client.get_object(Bucket=self.bucket, Key=f"data/cache/{key}.json")["Body"].read())
        return None

    def write(self, name, value, lasting=True):
        path = self.out / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(value, ensure_ascii=False, sort_keys=True) + "\n", encoding="utf-8")
        if self.client:
            self.client.upload_file(
                str(path),
                self.bucket,
                f"data/{name}",
                ExtraArgs={
                    "ContentType": "application/json",
                    "CacheControl": r2.FOREVER if lasting else "public, max-age=3600",
                },
            )


def key_of(job):
    # The languages too: a new CLDR changes what a font covers.
    languages = hashlib.sha256((ROOT / "Typecask" / "Languages.json").read_bytes()).hexdigest()
    return hashlib.sha256(json.dumps([FORMAT, languages, job], sort_keys=True).encode()).hexdigest()[:32]


def build(tag, catalog, out, jobs, only=None):
    casks = {cask["token"]: cask for cask in json.loads(catalog.read_text())["casks"]}
    zips = json.loads(fetch(f"{DOWNLOADS}manifests/{tag}.json"))["casks"]
    web = json.loads(fetch(f"{WEB_FONTS}manifests/v2/{tag}.json"))["casks"]
    store, entries, pending, failed = Store(out), {}, {}, {}
    for token, cask in sorted(casks.items()):
        if only and token not in only:
            continue
        job = {"token": token, "primary": cask["primaryFont"]}
        if "zip" in zips.get(token, {}):
            job["zip"] = zips[token]["zip"]
        elif token in web:
            job["web"] = [face["file"] for face in web[token]["faces"]]
        else:
            failed[token] = "neither a zip nor web fonts"
            continue
        key = key_of(job)
        if kept := store.cached(key):
            entries[token] = kept
        else:
            pending[token] = (job, key, zips.get(token, {}).get("bytes", 0))
    print(f"{len(casks)} casks: {len(entries)} read before, {len(pending)} to read", flush=True)
    started = time.monotonic()
    with ProcessPoolExecutor(jobs) as pool:
        # The large ones first, so none is left running alone at the end.
        ordered = sorted(pending.values(), key=lambda item: (-item[2], item[0]["token"]))
        futures = [pool.submit(read_cask, job) for job, _, _ in ordered]
        for done, future in enumerate(as_completed(futures), 1):
            token, entry, error = future.result()
            if error:
                failed[token] = error
                print(f"::warning title=Font data::{token}: {error}", flush=True)
                continue
            store.write(f"cache/{pending[token][1]}.json", entry)
            entries[token] = entry
            if done % 100 == 0 or done == len(futures):
                print(f"[{done}/{len(futures)}, {(time.monotonic() - started) / 60:.1f} min]", flush=True)
    if len(failed) > MAX_FAILURES:
        sys.exit(f"{len(failed)} casks failed, more than {MAX_FAILURES}: not writing the manifest")
    nearest = similar(entries, casks)
    made = {
        token: {key: value for key, value in entry.items() if key not in ("shapes", "missing")}
        | {"similar": nearest.get(token, []), "featureNames": telling(entry["featureNames"])}
        for token, entry in entries.items()
    }
    store.write(f"manifests/v1/{tag}.json", {"casks": made}, lasting=False)
    print(f"{len(made)} casks, {len(nearest)} with similar ones, {len(failed)} failed")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    built = commands.add_parser("build")
    built.add_argument("out", type=Path)
    built.add_argument("--tag", required=True, help="the fonts release, fonts-YYYYMMDD-N")
    built.add_argument("--catalog", type=Path, required=True, help="the catalog that release's app has")
    built.add_argument("--jobs", type=int, default=os.cpu_count() or 1)
    built.add_argument("--only", nargs="+", metavar="TOKEN", help="just these casks")
    arguments = parser.parse_args()
    build(arguments.tag, arguments.catalog, arguments.out, arguments.jobs, arguments.only)


if __name__ == "__main__":
    sys.exit(main())
