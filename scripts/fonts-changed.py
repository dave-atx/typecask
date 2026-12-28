#!/usr/bin/env python3
"""Says whether a fonts build changed anything worth publishing: prints true or false.

    scripts/fonts-changed.py [BASE]

Compares the files a build generates with the ones at BASE (default HEAD). The lock's `rank`, `left`
and order, and the date both it and the catalog were made, don't count: Google's popularity order moves
within hours, which once made a pull request of 1,295 new ranks and nothing else. A rank that matters,
by changing which of two casks ships a face, changes the catalog too.
"""

import argparse
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = "Typecask/Catalog.json"
LOCK = "fonts.lock.json"
# Everything else the Fonts workflow commits, apart from the pin, which publishing writes.
GENERATED = [
    "Typecask/AppleFonts.json",
    "Typecask/Previews",
    "Typecask/Licenses.deflate",
    "Licenses",
    "scripts/licenses/undecided",
    "scripts/descriptions.json",
]


def git(*arguments):
    return subprocess.run(["git", "-C", ROOT, *arguments], check=True, capture_output=True, text=True).stdout


def catalog_contents(text):
    catalog = json.loads(text)
    catalog.pop("generated", None)
    return catalog


def lock_contents(text):
    lock = json.loads(text)
    for key in ("generated", "left"):
        lock.pop(key, None)
    lock["casks"] = {
        entry["token"]: {key: value for key, value in entry.items() if key != "rank"} for entry in lock["casks"]
    }
    return lock


def changed(base):
    for path, contents in ((CATALOG, catalog_contents), (LOCK, lock_contents)):
        if contents((ROOT / path).read_text()) != contents(git("show", f"{base}:{path}")):
            return True
    if git("diff", "--name-only", base, "--", *GENERATED):
        return True
    return bool(git("ls-files", "--others", "--exclude-standard", "--", *GENERATED))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("base", nargs="?", default="HEAD", help="the revision to compare with (default HEAD)")
    print("true" if changed(parser.parse_args().base) else "false")


if __name__ == "__main__":
    main()
