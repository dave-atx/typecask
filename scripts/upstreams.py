#!/usr/bin/env python3
"""Lists the releases in scripts/upstreams.json that are due another look.

    scripts/upstreams.py list [--markdown]

Google Fonts can be behind the project a family comes from. upstreams.json has the families built from the project's
own release instead, each pinned to one that was compared with Google's copy by hand: the characters it has, its
letters' widths, its line height, its names, and its license. A newer release isn't taken by itself, since one can
leave a family worse off: Grandstander's italic came out upright. It's listed here, and in the fonts pull request, to
compare and pin in turn. So is a family whose directory in google/fonts has changed since (`googleTree`), as
Google's copy may have caught up or gone ahead: compare them, then update the tree, or take the entry out to go
back to Google's.
"""

import argparse
import json
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOCK = ROOT / "fonts.lock.json"
UPSTREAMS = ROOT / "scripts" / "upstreams.json"
GITHUB_REPO = re.compile(r"https://github\.com/([\w.-]+)/([\w.-]+)/releases/")


def latest_releases(repos):
    """Each repository's latest release, by (owner, name); None where GitHub has none."""
    repos = sorted(repos)
    query = " ".join(
        f'r{index}: repository(owner: "{owner}", name: "{name}") {{ latestRelease {{ tagName url }} }}'
        for index, (owner, name) in enumerate(repos)
    )
    # gh exits with an error when any one repository is gone, and still prints the others.
    output = subprocess.run(
        ["gh", "api", "graphql", "-f", f"query={{{query}}}"], check=False, capture_output=True, text=True
    )
    data = json.loads(output.stdout or "{}").get("data")
    if not data:
        raise SystemExit(f"GitHub didn't answer: {output.stderr.strip()[:300]}")
    return {repo: (data.get(f"r{index}") or {}).get("latestRelease") for index, repo in enumerate(repos)}


def due():
    """(token, name, why) for each pin that a newer release, or a change of Google's, has overtaken."""
    pins = json.loads(UPSTREAMS.read_text())
    locked = {entry["token"]: entry for entry in json.loads(LOCK.read_text())["casks"]}
    repos = {token: GITHUB_REPO.match(pin["url"]).groups() for token, pin in pins.items()}
    releases = latest_releases(set(repos.values()))
    for token, pin in pins.items():
        entry = locked.get(token, {})
        name = entry.get("name", token)
        release = releases[repos[token]]
        if not release:
            yield token, name, "its repository has no release any more"
        elif release["tagName"] != pin["tag"]:
            yield token, name, f"[{release['tagName']}]({release['url']}) is out, and {pin['tag']} is pinned"
        if (entry.get("google") or {}).get("tree") != pin["googleTree"]:
            yield token, name, "google/fonts has changed its copy"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    listing = commands.add_parser("list", help="list the pins to look at again")
    listing.add_argument("--markdown", action="store_true", help="as a list, for a pull request")
    arguments = parser.parse_args()
    for token, name, why in due():
        print(f"- {name} `{token}`: {why}" if arguments.markdown else f"{token}: {why}")


if __name__ == "__main__":
    main()
