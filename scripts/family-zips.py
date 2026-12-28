#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = ["fonttools==4.67.0", "brotli==1.2.0", "lxml==6.1.3", "uharfbuzz==0.51.1", "boto3==1.40.70"]
# ///
"""Makes the site's downloads: a zip of every font file a cask installs on a computer, with its license.

    uv run --script scripts/family-zips.py build --ref release-1.2.1 --jobs 4 --tag fonts-YYYYMMDD-N OUT

The app ships a family's core styles, but a computer wants the whole family. So each zip has every font file
the Homebrew cask installs, Light and Medium included, from the download fonts.lock.json pins and byte for
byte as its makers released it, with LICENSE.txt and a Read Me.txt that says how to install them.

--ref is the commit the casks come from: its lock, catalog and licenses. The license policy is this checkout's,
applied to every file in the zip rather than only those the app ships, so a cask that can't ship has no zip,
whatever the release holds. A license kept in scripts/licenses/casks/ since then replaces the release's.

Everything's named by a hash of its bytes, then by the name to save it as:

    zip/HASH/ABeeZee.zip          the family
    file/HASH/Oswald[wght].ttf    for a family that's one OFL file carrying its own copyright and license, the
                                  file as it is, which needs no unzipping
    cache/KEY.json                what a cask's sources made, so a later run skips it
    manifests/TAG.json            each cask's zip, size and styles, which the site reads

A zip over MAX_ZIP isn't kept: the site sends people to its makers for it. The same lock makes the same zips:
entries are sorted and dated by the cask's last update. With R2's credentials each cask goes up as it's made.
Without them they're left in OUT, laid out by key.
"""

import argparse
import hashlib
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import unicodedata
import zipfile
from concurrent.futures import ProcessPoolExecutor, as_completed
from pathlib import Path

import license_policy
import r2
from fontTools.ttLib import TTCollection, TTFont

spec = importlib.util.spec_from_file_location("build_catalog", Path(__file__).with_name("build-catalog.py"))
pipeline = importlib.util.module_from_spec(spec)
# Its dataclasses look their module up by name.
sys.modules["build_catalog"] = pipeline
spec.loader.exec_module(pipeline)

# Bump when what goes in a zip or its manifest entry changes, so cached casks are made again.
FORMAT = 1
MAX_ZIP = 250_000_000
# More casks than this failing means something's wrong with this script or the network, not with a cask.
MAX_FAILURES = 25
CONTENT_TYPES = {".zip": "application/zip", ".ttf": "font/ttf", ".otf": "font/otf", ".json": "application/json"}

READ_ME = """\
{name}{version}
https://typecask.app/fonts/{slug}/

These are {name}'s font files as its makers released them.{personal}

To install them:

- On a Mac, select every font file in this folder and open them, then click Install in Font Book.
- On Windows, select every font file, right-click, and choose Install.
- On Linux, copy the font files to ~/.local/share/fonts, then run fc-cache -f.
- On an iPhone or iPad, open the page above, which installs {name} with Typecask, a free app.

LICENSE.txt is the license the fonts come under. Keep it with them when you share them.

From its makers: {homepage}
"""


def name_of(font, ids):
    for number in ids:
        if value := font["name"].getDebugName(number):
            return value.strip()
    return ""


def styles_of(font):
    """The styles in one face, as (family, order, name): a variable font's named instances, else its own."""
    family = name_of(font, (16, 1))
    os2 = font.get("OS/2")
    weight, width = (os2.usWeightClass, os2.usWidthClass) if os2 else (400, 5)
    name = name_of(font, (17, 2)) or "Regular"
    slanted = bool(re.search(r"italic|oblique", name, re.IGNORECASE))
    found = []
    if "fvar" in font:
        for instance in font["fvar"].instances:
            if style := font["name"].getDebugName(instance.subfamilyNameID):
                at = instance.coordinates
                # Normal width first, then the ones nearest it.
                order = (abs(at.get("wdth", 100) - 100), at.get("wdth", 100), slanted, at.get("wght", 400))
                found.append((family, order, style.strip()))
    return found or [(family, (abs(width - 5), width, slanted, weight), name)]


def read(path):
    """The file's styles, and what each of its faces says of its license."""
    collection = path.suffix.lower() in pipeline.COLLECTION_SUFFIXES
    styles, statements = [], set()
    with TTCollection(path, lazy=True) if collection else TTFont(path, lazy=True) as opened:
        for font in opened.fonts if collection else [opened]:
            styles += styles_of(font)
            texts = [font["name"].getDebugName(number) or "" for number in (0, 13, 14)]
            statements.add((*texts, font["OS/2"].fsType if "OS/2" in font else 0))
    return styles, [license_policy.Statement(*statement) for statement in sorted(statements)]


def style_names(styles):
    """Each style once, in order of family, width, slant and weight, with its family where there's more than one."""
    ordered = sorted(set(styles), key=lambda style: (style[0], style[1], style[2]))
    several = len({family for family, _, _ in ordered}) > 1
    return list(dict.fromkeys(f"{family} {name}" if several else name for family, _, name in ordered))


def file_name(name):
    """The font's name as a file's, plain enough for a URL: ASCII, with hyphens for spaces."""
    plain = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode()
    return re.sub(r"[^A-Za-z0-9.+_]+", "-", plain).strip("-.") or None


def write_zip(path, contents, date):
    """contents is (name, bytes) pairs. Nothing about the machine or the moment goes in."""
    with zipfile.ZipFile(path, "w") as file:
        for name, data in contents:
            info = zipfile.ZipInfo(name, date_time=(*date, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.create_system = 3
            info.external_attr = 0o644 << 16
            file.writestr(info, data, compresslevel=9)


def keep(path, folder, name, out):
    """Moves a finished file to its key in OUT and returns the key."""
    key = f"{folder}/{pipeline.sha256_of(path)[:32]}/{name}"
    (out / key).parent.mkdir(parents=True, exist_ok=True)
    path.replace(out / key)
    return key


def make(entry, cask, license, mirrored, out):
    """The cask's manifest entry, once its files are in OUT. Raises Skip for a cask that can't have a zip."""
    token = entry["token"]
    with tempfile.TemporaryDirectory(prefix=f"zip-{token}-", dir=pipeline.WORK) as scratch:
        work = Path(scratch)
        root = pipeline.stage(entry, work, mirrored)
        paths, styles, statements = [], [], []
        for artifact in dict.fromkeys(entry["artifacts"]):
            path = root / artifact
            if path.suffix.lower() not in pipeline.FONT_SUFFIXES or not path.is_file():
                continue
            try:
                found, says = read(path)
            except Exception as error:  # noqa: BLE001 - one unreadable file shouldn't cost the cask
                print(f"{token}: can't read {path.name} ({type(error).__name__}: {error}); leaving it out")
                continue
            paths.append(path)
            styles += found
            statements += says
        if not paths:
            raise pipeline.Skip("no usable font files")
        if verdict := license_policy.problem(token, license, statements):
            raise pipeline.Skip(verdict.reason)
        # In one folder, since that's what there is to select and open. Two files of one name keep their folders.
        names = [path.name.casefold() for path in paths]
        contents = [
            (path.name if names.count(path.name.casefold()) == 1 else f"{path.parent.name}/{path.name}", path)
            for path in paths
        ]
        if len({name.casefold() for name, _ in contents}) < len(contents):
            raise ValueError("two files would have the same name")
        barred = license_policy.noncommercial(token)
        read_me = READ_ME.format(
            name=cask["name"],
            version=f" {cask['version']}" if cask.get("version") else "",
            slug=re.sub(r"\+", "-plus", token.removeprefix("font-")),
            personal=f" They're for personal use only: {barred} doesn't allow commercial use." if barred else "",
            homepage=cask["homepage"],
        )
        date = tuple(int(part) for part in (entry.get("updated") or "1980-01-01").split("-"))
        zipped = work / "family.zip"
        write_zip(
            zipped,
            [(name, path.read_bytes()) for name, path in sorted(contents, key=lambda item: item[0])]
            + [("LICENSE.txt", license.encode()), ("Read Me.txt", read_me.encode())],
            date,
        )
        size = zipped.stat().st_size
        made = {"files": len(paths), "styles": style_names(styles), "bytes": size}
        if size > MAX_ZIP:
            return made
        made["zip"] = keep(zipped, "zip", f"{file_name(cask['name']) or token}.zip", out)
        if len(paths) == 1 and carries_license(token, license, paths[0], statements):
            alone = work / "alone"
            shutil.copyfile(paths[0], alone)
            made |= {"file": keep(alone, "file", paths[0].name, out), "fileBytes": paths[0].stat().st_size}
        return made


def carries_license(token, license, path, statements):
    """Whether one file can go out alone: the OFL takes a copyright and license in the font's own name table as
    the notice every copy has to have. Other licenses ask for their whole text."""
    return (
        path.suffix.lower() in (".ttf", ".otf")
        and license_policy.is_plain_ofl(license)
        and all(
            says.copyright and "OFL" in license_policy.families(f"{says.license} {says.url}") for says in statements
        )
    )


def job(arguments):
    """Runs in a worker process: (token, manifest entry or None, why not, whether that's a failure to retry)."""
    entry = arguments[0]
    try:
        return entry["token"], make(*arguments), None, False
    except pipeline.Skip as error:
        return entry["token"], None, str(error), False
    except Exception as error:  # noqa: BLE001 - one bad download shouldn't cost the run
        return entry["token"], None, f"{type(error).__name__}: {error}", True


def cask_key(entry, cask, license):
    """A hash of everything a cask's zip is made from, so the same sources are made once."""
    parts = [FORMAT, MAX_ZIP, entry["source"], entry["artifacts"], entry.get("updated"), license]
    parts += [cask["name"], cask.get("version"), cask["homepage"], license_policy.noncommercial(entry["token"])]
    return hashlib.sha256(json.dumps(parts, sort_keys=True).encode()).hexdigest()[:32]


def release(ref):
    """The lock's entries for the casks in the catalog at `ref`, the catalog's records, and their licenses."""

    def show(path):
        return json.loads(subprocess.run(["git", "show", f"{ref}:{path}"], check=True, capture_output=True).stdout)

    lock, catalog = show("fonts.lock.json"), show("Typecask/Catalog.json")
    casks = {cask["token"]: cask for cask in catalog["casks"]}
    entries = [entry for entry in lock["casks"] if entry["token"] in casks]
    licenses = {}
    with tempfile.TemporaryFile() as archive:
        subprocess.run(["git", "archive", ref, "Licenses"], check=True, stdout=archive)
        archive.seek(0)
        with tarfile.open(fileobj=archive) as files:
            for member in files:
                if member.isfile():
                    licenses[Path(member.name).stem] = files.extractfile(member).read().decode(errors="replace")
    for path in pipeline.KEPT_LICENSES.glob("*.txt"):
        licenses[path.stem] = path.read_text()
    return lock["googleFonts"], entries, casks, licenses


class Store:
    """The bucket, or just OUT without credentials."""

    def __init__(self, out):
        self.out = out
        self.bucket = os.environ.get("R2_DOWNLOADS_BUCKET", "typecask-downloads")
        self.client = r2.connect(self.bucket)
        self.stored = r2.sizes(self.client, self.bucket) if self.client else {}
        # Nothing here deletes an old release's zips, so the bucket only grows; this says when to look.
        self.cap = float(os.environ.get("R2_DOWNLOADS_MAX_GB", "40")) * 1e9

    def cached(self, key):
        name = f"cache/{key}.json"
        if name in self.stored:
            return json.loads(self.client.get_object(Bucket=self.bucket, Key=name)["Body"].read())
        return json.loads((self.out / name).read_text()) if (self.out / name).is_file() else None

    def put(self, key, lasting=True):
        """Uploads out/KEY, unless it's a lasting one the bucket has: a zip is named by what's in it. A release's
        manifest isn't, and is written over when the release is run again."""
        if not self.client:
            return
        path = self.out / key
        size = path.stat().st_size
        if key not in self.stored or not lasting:
            if sum(self.stored.values()) + size > self.cap:
                sys.exit(f"{self.bucket} would pass R2_DOWNLOADS_MAX_GB, {self.cap / 1e9:.0f} GB: clear it out first")
            self.client.upload_file(
                str(path),
                self.bucket,
                key,
                ExtraArgs={
                    "ContentType": CONTENT_TYPES[path.suffix.lower()],
                    "CacheControl": r2.FOREVER if lasting else "public, max-age=3600",
                },
            )
            self.stored[key] = size
        path.unlink()

    def write(self, key, value, lasting=True):
        path = self.out / key
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(value, ensure_ascii=False, sort_keys=True) + "\n", encoding="utf-8")
        self.put(key, lasting)


def build(ref, out, jobs, tag=None, only=None):
    out.mkdir(parents=True, exist_ok=True)
    pipeline.WORK.mkdir(parents=True, exist_ok=True)
    commit, entries, casks, licenses = release(ref)
    if only:
        entries = [entry for entry in entries if entry["token"] in only]
    store = Store(out)
    made, withheld, failed, pending = {}, {}, {}, []
    for entry in entries:
        token = entry["token"]
        license = licenses.get(token, "")
        key = cask_key(entry, casks[token], license)
        # Asked again each time: a license can be denied after its zip was made.
        if verdict := license_policy.problem(token, license):
            withheld[token] = verdict.reason
        elif kept := store.cached(key):
            made[token] = kept
        else:
            pending.append((entry, license, key))
    print(
        f"{len(entries)} casks: {len(made)} made before, {len(withheld)} withheld, {len(pending)} to make", flush=True
    )
    google = [entry for entry, _, _ in pending if "google" in entry["source"]]
    if google:
        pipeline.update_clone(commit)
        pipeline.checkout(commit, {entry["source"]["google"] for entry in google})
    mirrored = pipeline.mirrored_hashes() if len(google) < len(pending) else set()
    keys = {entry["token"]: key for entry, _, key in pending}
    started = time.monotonic()
    with ProcessPoolExecutor(jobs) as pool:
        futures = [
            pool.submit(job, (entry, casks[entry["token"]], license, mirrored, out)) for entry, license, _ in pending
        ]
        for done, future in enumerate(as_completed(futures), 1):
            token, entry, reason, retry = future.result()
            progress = f"[{done}/{len(pending)}, {(time.monotonic() - started) / 60:.0f} min]"
            if not entry:
                (failed if retry else withheld)[token] = reason
                print(f"{progress} {token}: no zip: {reason}", flush=True)
                continue
            for kind in ("zip", "file"):
                if kind in entry:
                    store.put(entry[kind])
            store.write(f"cache/{keys[token]}.json", entry)
            made[token] = entry
            print(f"{progress} {token}: {entry['files']} files, {entry['bytes'] / 1e6:.1f} MB", flush=True)
    total = sum(entry["bytes"] for entry in made.values() if "zip" in entry)
    large = sorted(token for token, entry in made.items() if "zip" not in entry)
    print(f"{len(made)} casks, {total / 1e9:.1f} GB of zips; too large to keep: {', '.join(large) or 'none'}")
    for title, reasons in (("Withheld", withheld), ("Failed", failed)):
        for token, reason in sorted(reasons.items()):
            print(f"::warning title=Family zips::{title}: {token}: {reason}")
    if len(failed) > MAX_FAILURES:
        sys.exit(f"{len(failed)} casks failed, more than {MAX_FAILURES}: not publishing the manifest")
    if tag:
        store.write(f"manifests/{tag}.json", {"casks": made}, lasting=False)
        print(f"{'published' if store.client else 'wrote'} manifests/{tag}.json")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    built = commands.add_parser("build")
    built.add_argument("out", type=Path)
    built.add_argument("--ref", required=True, help="the commit, branch or tag whose casks to zip")
    built.add_argument("--tag", help="the fonts release that commit pins, to name the manifest by")
    built.add_argument("--jobs", type=int, default=os.cpu_count() or 1)
    built.add_argument("--only", nargs="+", metavar="TOKEN", help="just these casks")
    arguments = parser.parse_args()
    build(arguments.ref, arguments.out, arguments.jobs, arguments.tag, arguments.only)


if __name__ == "__main__":
    sys.exit(main())
