#!/usr/bin/env python3
"""Checks site/data/alternatives.toml, the free alternatives: run check before committing a change to it.

Every match has to be in the catalog, a catalog font the text names has to be a match, and one that promises a document's spacing has to link the source that says so.
"""

import json
import re
import sys
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
KINDS = {"spacing", "close", "look"}


def named(font, catalog):
    """Catalog fonts an entry's text names and doesn't offer. Its mentions are the ones that's right for."""
    matches = font.get("matches", [])
    text = " ".join([font.get("about", ""), *(match.get("why", "") for match in matches)])
    offered = [catalog[match["token"]] for match in matches if match.get("token") in catalog]
    offered += [font.get("name", ""), *font.get("mentions", [])]
    for name in sorted(set(catalog.values())):
        if len(name) < 4 or any(name in other for other in offered):
            continue
        if re.search(rf"(?<!\w){re.escape(name)}(?!\w)", text):
            yield name


def problems(fonts, tokens, guides):
    slugs, names = set(), {}
    for font in fonts:
        slug = font.get("slug", "")
        where = slug or font.get("name", "a font with no slug")
        if not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", slug) or slug in slugs:
            yield f"{where}: its slug is missing, malformed or used twice"
        slugs.add(slug)
        if not font.get("name") or not font.get("about"):
            yield f"{where}: needs a name and an about"
        for name in [font.get("name", ""), *font.get("aliases", [])]:
            key = re.sub(r"[\W_]", "", name).casefold()
            if names.setdefault(key, slug) != slug:
                yield f"{where}: {name} is {names[key]}'s too"
        if font.get("guide") and font["guide"] not in guides:
            yield f"{where}: there's no guide {font['guide']}"
        if not font.get("matches"):
            yield f"{where}: has no matches"
        for match in font.get("matches", []):
            token = match.get("token")
            if token not in tokens:
                yield f"{where}: {token} isn't in the catalog"
            if match.get("kind") not in KINDS:
                yield f"{where}: {token}'s kind is {match.get('kind')}, not one of {', '.join(sorted(KINDS))}"
            elif match["kind"] != "look" and not match.get("source", "").startswith("https://"):
                yield f"{where}: {token} promises spacing and has no source"
            if not match.get("why"):
                yield f"{where}: {token} has no why"
        for name in named(font, tokens):
            yield f"{where}: names {name} and doesn't offer it. Add it as a match, or to mentions"


def main():
    if sys.argv[1:] != ["check"]:
        sys.exit("usage: scripts/alternatives.py check")
    fonts = tomllib.loads((ROOT / "site/data/alternatives.toml").read_text())["fonts"]
    catalog = json.loads((ROOT / "Typecask/Catalog.json").read_text())
    guides = {path.stem for path in (ROOT / "articles").glob("*.md")}
    found = list(problems(fonts, {cask["token"]: cask["name"] for cask in catalog["casks"]}, guides))
    for problem in found:
        print(problem, file=sys.stderr)
    if found:
        sys.exit(1)
    print(f"{len(fonts)} fonts with free alternatives")


if __name__ == "__main__":
    main()
