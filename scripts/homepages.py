#!/usr/bin/env python3
"""Finds the original project behind each Google Fonts family, for its home page in scripts/homepages.json.

    scripts/homepages.py draft [TOKEN ...]   add an entry for each Google family the file lacks
    scripts/homepages.py list [--markdown]   list the families with no entry

Homebrew gives a Google family its page on fonts.google.com. The font's own site, or else the repository it's made
in, says more and credits whoever made it. draft looks, in order, for:

  1. the site Google's METADATA.pb gives the family (minisite_url)
  2. the site of its repository, unless the site serves several repositories, as a foundry's front page does
  3. the repository itself

The repository is the one the font's own copyright line names, else the one METADATA.pb does. Most of those are
Google's forks, so a fork is followed to the repository it came from. A site counts only if it answers and has
the family's name on it. What draft finds is for review by hand, so it never replaces an entry: correct one in
place, or delete it to draft it again. A null entry keeps the page Homebrew gives. build-catalog.py reads the file as
it assembles the catalog, and `build-catalog.py homepages` puts it into the catalog without a build.
"""

import argparse
import json
import re
import subprocess
import urllib.error
import urllib.parse
import urllib.request
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "Typecask" / "Catalog.json"
LOCK = ROOT / "fonts.lock.json"
HOMEPAGES = ROOT / "scripts" / "homepages.json"
USER_AGENT = "Mozilla/5.0 (compatible; Typecask)"
# Google's own accounts: its repositories are forks or mirrors, not where a font comes from.
GOOGLE_OWNERS = {"google", "googlefonts", "googlei18n", "notofonts", "librefonts"}
# Accounts of people who maintain fonts for Google, or mirrored its directory, so a fork of theirs isn't the
# original either. The copyright line can still name one.
SECONDHAND_OWNERS = {"aaronbell", "davelab6", "kalapi", "m4rc1e", "r4mzes"}
GITHUB_REPO = re.compile(r"https?://(?:www\.)?github\.com/([\w.-]+)/([\w.-]+)")
REPO_FIELDS = "nameWithOwner url homepageUrl parent { nameWithOwner }"
# How many lookups one GraphQL query makes: GitHub times out on queries of much more.
BATCH = 40


def is_google_page(url):
    return bool(re.match(r"https?://(fonts\.google\.com/|github\.com/google/fonts\b)", url or ""))


def undrafted(casks, homepages):
    """The catalog's records that still have Google's page and no entry. A Nerd Font version has none of its
    own: it takes the page of the cask it patches."""
    return [
        cask
        for cask in casks
        if cask["token"] not in homepages and not cask["glyphs"] and is_google_page(cask["homepage"])
    ]


def graphql(fields):
    """The results of a list of GraphQL repository lookups, in order, with None for one GitHub can't find."""
    results = []
    for start in range(0, len(fields), BATCH):
        batch = fields[start : start + BATCH]
        query = "{" + " ".join(f"r{index}: {field}" for index, field in enumerate(batch)) + "}"
        # gh exits with an error when any one repository is gone, and still prints the others.
        output = subprocess.run(
            ["gh", "api", "graphql", "-f", f"query={query}"], check=False, capture_output=True, text=True
        )
        data = json.loads(output.stdout or "{}").get("data")
        if not data:
            raise SystemExit(f"GitHub didn't answer: {output.stderr.strip()[:300]}")
        results += [data.get(f"r{index}") for index in range(len(batch))]
    return results


def slug(url):
    """The owner/name of a GitHub address, lowercased, or None."""
    match = GITHUB_REPO.match(url or "")
    return f"{match[1]}/{match[2].removesuffix('.git')}".lower().rstrip(".") if match else None


def metadata(casks, locked, commit):
    """Each cask's METADATA.pb in google/fonts at `commit`, by token."""
    directories = {}
    for cask in casks:
        entry = locked.get(cask["token"], {})
        if directory := entry.get("source", {}).get("google") or (entry.get("google") or {}).get("directory"):
            directories[cask["token"]] = directory
    blobs = graphql(
        [
            f'repository(owner: "google", name: "fonts") {{ object(expression: "{commit}:{directory}/METADATA.pb")'
            " { ... on Blob { text } } }"
            for directory in directories.values()
        ]
    )
    return {
        token: ((blob or {}).get("object") or {}).get("text") or ""
        for token, blob in zip(directories, blobs, strict=True)
    }


def look_up(slugs, repos):
    """Adds each repository to `repos` by the name asked for, and those it was forked from."""
    while missing := sorted(set(slugs) - repos.keys() - {None}):
        fields = []
        for name in missing:
            owner, repo = name.split("/")
            fields.append(f'repository(owner: "{owner}", name: "{repo}") {{ {REPO_FIELDS} }}')
        repos.update(zip(missing, graphql(fields), strict=True))
        slugs = [
            repo["parent"]["nameWithOwner"].lower()
            for name in missing
            if (repo := repos[name]) and repo["parent"] and owner_of(repo) in GOOGLE_OWNERS | SECONDHAND_OWNERS
        ]


def owner_of(repo):
    return repo["nameWithOwner"].split("/")[0].lower()


def original(name, repos, named=False):
    """The repository a fork of Google's came from, or `name`'s own; None where that's still Google's.
    `named` when the font's copyright line gives it, which is enough to trust any account but Google's."""
    seen = set()
    while name and name not in seen and (repo := repos.get(name)):
        seen.add(name)
        if owner_of(repo) not in (GOOGLE_OWNERS if named else GOOGLE_OWNERS | SECONDHAND_OWNERS):
            return repo
        # Only the repository the line names has its word for it, not one that was forked from.
        named = False
        name = repo["parent"]["nameWithOwner"].lower() if repo["parent"] else None
    return None


def normalized(text):
    return re.sub(r"[\W_]+", "", text.casefold())


def page_names(url, name):
    """The address `url` settles on if its page has the font's name, over https where it answers, or None."""
    addresses = [re.sub(r"^http:", "https:", url), url]
    for address in dict.fromkeys(addresses):
        request = urllib.request.Request(address, headers={"User-Agent": USER_AGENT})
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                text = response.read(3_000_000).decode(errors="replace")
        except (OSError, ValueError, urllib.error.URLError):
            continue
        return address if normalized(name) in normalized(text) else None
    return None


def family_name(name):
    """The name a site would use: Playwrite for Playwrite GB S Guides, Alegreya Sans for Alegreya Sans SC."""
    if name.startswith("Playwrite"):
        return "Playwrite"
    return re.sub(
        r" (SC|Guides|Text|Display|Condensed|Expanded|Ink|Inline|Shade|Outline|Hairline|Spice|Tint)$", "", name
    )


def draft(tokens):
    homepages = json.loads(HOMEPAGES.read_text()) if HOMEPAGES.is_file() else {}
    lock = json.loads(LOCK.read_text())
    locked = {entry["token"]: entry for entry in lock["casks"]}
    casks = undrafted(json.loads(CATALOG.read_text())["casks"], homepages)
    if tokens:
        casks = [cask for cask in casks if cask["token"] in tokens]
    texts = metadata(casks, locked, lock["googleFonts"])
    copyrights, sources, minisites = {}, {}, {}
    for token, text in texts.items():
        lines = re.findall(r'^\s*copyright: "([^"]*)"', text, re.MULTILINE)
        copyrights[token] = sorted({slug(match[0]) for line in lines for match in GITHUB_REPO.finditer(line)})
        source = re.search(r'^\s*repository_url: "([^"]*)"', text, re.MULTILINE)
        sources[token] = slug(source[1]) if source else None
        minisite = re.search(r'^\s*minisite_url: "([^"]*)"', text, re.MULTILINE)
        minisites[token] = minisite[1] if minisite else None
    repos = {}
    look_up([name for names in copyrights.values() for name in names] + list(sources.values()), repos)

    # Which repositories give each site as theirs, to tell a font's site from a foundry's front page.
    shared = defaultdict(set)
    for repo in filter(None, repos.values()):
        if repo["homepageUrl"] and owner_of(repo) not in GOOGLE_OWNERS:
            shared[normalized(repo["homepageUrl"])].add(repo["nameWithOwner"])

    def find(cask):
        token = cask["token"]
        repo = next(filter(None, (original(name, repos, named=True) for name in copyrights.get(token, []))), None)
        repo = repo or original(sources.get(token), repos)
        candidates = [minisites.get(token)]
        if repo and len(shared[normalized(repo["homepageUrl"] or "")]) == 1:
            candidates.append(repo["homepageUrl"])
        for site in filter(None, candidates):
            site = site.strip()
            site = site if "://" in site else f"https://{site}"
            if not GITHUB_REPO.match(site) and not is_google_page(site):
                if found := page_names(site, family_name(cask["name"])):
                    return token, found
                print(f"{token}: {site} doesn't answer or doesn't name {family_name(cask['name'])}")
        return token, repo["url"] if repo else None

    with ThreadPoolExecutor(16) as pool:
        found = dict(pool.map(find, casks))
    homepages |= found
    HOMEPAGES.write_text(json.dumps(dict(sorted(homepages.items())), indent=2, ensure_ascii=False) + "\n")
    print(f"drafted {len(found)}: {sum(map(bool, found.values()))} with a home page, the rest only on Google Fonts")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    drafting = commands.add_parser("draft", help="add an entry for each Google family the file lacks")
    drafting.add_argument("tokens", nargs="*", metavar="TOKEN")
    listing = commands.add_parser("list", help="list the Google families with no entry")
    listing.add_argument("--markdown", action="store_true", help="as a list of links, for a pull request")
    arguments = parser.parse_args()
    if arguments.command == "draft":
        draft(arguments.tokens)
        return
    homepages = json.loads(HOMEPAGES.read_text())
    for cask in undrafted(json.loads(CATALOG.read_text())["casks"], homepages):
        if arguments.markdown:
            print(f"- [{cask['name']}]({cask['homepage']}) `{cask['token']}`")
        else:
            print(cask["token"])


if __name__ == "__main__":
    main()
