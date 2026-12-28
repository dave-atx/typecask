#!/usr/bin/env python3
"""Readies a release's catalog and previews for the site, once site-catalog.sh has put them in site/.

    scripts/site-data.py CATALOG PREVIEWS

- Each preview is renamed by what's in it, HASH.ttf, and the catalog's previewFile follows, so a browser can
  keep it for good (site/static/_headers). The app's own names stay the same from one release to the next, so
  under those a browser had to ask about every preview on every page.
- A cask with no popularity rank gets UNRANKED, which sorts it last, as the app does. Hugo sorts a missing
  value first. _partials/rank.html shows no number for it.
"""

import hashlib
import json
import pathlib
import sys

UNRANKED = 99999  # site/layouts/_partials/rank.html knows it too


def main():
    catalog_path, previews = map(pathlib.Path, sys.argv[1:])
    catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
    names = {}
    for path in sorted(previews.iterdir()):
        names[path.name] = hashlib.sha256(path.read_bytes()).hexdigest()[:16] + path.suffix
        path.rename(previews / names[path.name])
    for cask in catalog["casks"]:
        cask["previewFile"] = names[cask["previewFile"]]
        cask.setdefault("popularity", UNRANKED)
    catalog_path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
