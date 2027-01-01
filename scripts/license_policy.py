#!/usr/bin/env python3
"""Decides whether a font's license lets Typecask ship it, from the texts alone, so the same files always
get the same answer. Nothing ships by default: a license nobody has allowed keeps its cask out.

    scripts/license_policy.py check                fail if the catalog lists a cask whose license isn't allowed
    scripts/license_policy.py list [--markdown]    the casks the last build left out until someone decides
    scripts/license_policy.py unread               the allowed licenses that still want a person's reading
    scripts/license_policy.py allow TOKEN [--name NAME] [--why WHY]
    scripts/license_policy.py deny TOKEN [--name NAME] [--why WHY]
                                                   record a decision, having read the text

A cask's license passes in one of two ways:

  1. It's the SIL Open Font License 1.1, word for word, with nothing beside it but copyright lines and the
     license's own introduction, and it came with the font.
  2. scripts/licenses/reviewed.json allows that exact text for that cask.

A license from the GitHub API is the repository's, not the fonts', which is how Consolas got in under someone
else's BSD license, so it always needs the second, even when it's the OFL. An entry is for one text, by a hash
of its words: a license that changes needs a new decision. Years don't count, so a new one in a copyright line
isn't a change.

The build has the fonts too, and asks what each says of its own license in its name table: it has to name the
license it ships with, and can't forbid embedding. `statements` in reviewed.json holds the exceptions.

A license can also reserve a font's name, which no changed copy may keep without permission. Nothing in a font says
whether it's a changed copy, so every cask whose name has a word that any license here reserves needs an entry
under `names` in reviewed.json, saying why it may: it's the maker's own, or has the maker's permission. Google's
fonts don't, since Google arranges that with their makers.

A cask with no decision is left out of the build, and what there is to read goes into
scripts/licenses/undecided/ for the fonts pull request: its license, what its fonts say where that differs, and any
reserved names it has.
Allowing it takes effect at the next build.
"""

import argparse
import functools
import hashlib
import json
import re
import sys
from dataclasses import asdict, dataclass
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "Typecask" / "Catalog.json"
LICENSES = ROOT / "Licenses"
LOCK = ROOT / "fonts.lock.json"
OFL_TEXT = ROOT / "scripts" / "licenses" / "OFL.txt"
REVIEWED = ROOT / "scripts" / "licenses" / "reviewed.json"
# TOKEN.txt, a license no one has decided on, TOKEN.fonts.json, what the cask's fonts say when they name another
# license, and TOKEN.names.json, the reserved names it has. build writes them afresh each time.
UNDECIDED = ROOT / "scripts" / "licenses" / "undecided"
# TOKEN.txt, a license kept by hand, which the next build takes ahead of any the cask comes with.
KEPT = ROOT / "scripts" / "licenses" / "casks"

OFL = "OFL-1.1"
YEARS = re.compile(r"\b(?:19|20)\d\d\b(?: (?:19|20)\d\d\b)*")
# From the OFL's first heading to its last words.
OFL_BODY = re.compile(r"preamble.*?other\s+dealings\s+in\s+the\s+font\s+software", re.IGNORECASE | re.DOTALL)
# The OFL's introduction and the headers build-catalog.py writes above a license, which say nothing of their own.
OFL_INTRODUCTION = re.compile(
    r"this font software is licensed under the sil open font licen[sc]e,? version 1\.1"
    r"|this licen[sc]e is (?:copied below,? and is also )?available with an? faq at"
    r"|this licen[sc]e is copied below"
    r"|its zip carries no licen[sc]e of its own|the cask['’]s download carries no licen[sc]e of its own"
    r"|with no reserved font names?|all rights reserved|https?://\S+|\S+@\S+",
    re.IGNORECASE,
)
# What each paragraph beside the OFL's body has to be.
OFL_BESIDE = re.compile(
    r"copyright|\(c\)|©|reserved font name|https?://|www\.|sil open font licen[sc]e|^licen[sc]e of "
    r"|trade ?mark|^version 1\.1\b|^[\W_]*$",
    re.IGNORECASE,
)
# Words of terms rather than of names. None of the catalog's 1,900-odd plain OFL files has one beside the
# license once its introduction is gone, so a text with one says something more, and someone has to read it.
TERMS = re.compile(
    r"\b(?:only|must|may|can|cannot|not|don't|shall|if|unless|except(?:ion|ions)?|provided|requires?d?|conditions?"
    r"|permi(?:t|ts|tted|ssion|ssions)|allow(?:s|ed)?|restrict\w*|prohibit\w*|forbid\w*|grant(?:s|ed)?|additional\w*"
    r"|us(?:e|es|ed|ing|age)|redistribut\w*|modif(?:y|ied)|sell|sold|sale|buy|pay|paid|purchase\w*|donat\w*"
    r"|free|freeware|shareware|trial|demo|evaluation|personal|private|educational|commercial\w*|non-?commercial\w*"
    r"|gpl\w*|lgpl|agpl|affero|gnu|creative|cc|apache|mit|bsd"
    r"|nur|nicht|kommerziell\w*|privat\w*|uniquement|solo|solamente)\b|禁止|商用|商业|商業|不得|仅限|僅限",
    re.IGNORECASE,
)
# The header build-catalog.py's github_license() writes. A google/fonts directory's own license is its fonts'.
REPOSITORY = re.compile(r"License of github\.com/(?!google/fonts/)")

# The licenses that a font's name table can name, to compare with the one it ships with.
FAMILIES = {
    "OFL": r"open font licen[sc]e|\bofl\b|scripts\.sil\.org|openfontlicense\.org",
    "Apache": r"\bapache\b",
    "Ubuntu": r"ubuntu font licen[sc]e",
    "IPA": r"ipa font licen[sc]e|licenses/ipafont|licenses/ipa\b|ipa_font_license",
    "Creative Commons": r"creative ?commons|\bcc[ -]by\b",
    "MIT": r"\bmit licen[sc]e|permission is hereby granted, free of charge",
    "BSD": r"redistribution and use in source and binary forms",
    "GUST": r"gust font licen[sc]e",
    "GPL": r"general public licen[sc]e|\bgpl|gnu\.org/",
}
# Licenses that keep a font's name, or any part of it, off a changed copy, its file name included. OFL 1.1 asks
# that only of the name people see, which no preview shows.
NAME_BARRED = {"IPA", "OFL-1.0"}
# Where a license names what it reserves: after the words, as nearly all do, or before them.
RESERVES = re.compile(
    r"reserved\s+(?:font\s+)?names?(?:\s*\(s\))?\s*(?:is|are)?[\s:,]*(.{0,400})", re.IGNORECASE | re.DOTALL
)
RESERVED_BEFORE = re.compile(r"[\"“]([^\"“”\n]{2,50})[\"”]\s+is\s+an?\s+reserved\s+font\s+name", re.IGNORECASE)
RESERVES_NONE = re.compile(r"\b(?:no|without)\s+(?:any\s+|the\s+)?reserved\s+font\s+names?", re.IGNORECASE)
QUOTED = re.compile(r"[\"“”„'‘’<«]+\s*([^\"“”„'‘’<>«»]{2,50}?)\s*[\"“”'‘’>»]+")
# Where a list of names without quotes ends.
NAMES_END = re.compile(
    r"\.\s|\.$|\n\s*\n|;|\[|©|\(c\)|https?:|\b(?:(?:for )?this (?:font|licen)|as applicable|copyright|all rights|licensed|is a trademark"
    r"|portions|digitized|refers)\b",
    re.IGNORECASE,
)
# Licenses that reserve names in words of their own, or whose makers' names they do.
NAMES_KEPT = {
    r"ubuntu font licen[sc]e": {"Ubuntu"},
    r"ipa font licen[sc]e": {"IPA"},
    r"names not containing either the words? .?bitstream": {"Bitstream", "Vera"},
}
# Where a PostScript name's words part: MoralerspaceNeon, IPAGothic.
CAPITALS = re.compile(r"(?<=[a-z])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])")
# One that isn't for commercial use says so in its name, as SPDX and Creative Commons write it.
NONCOMMERCIAL = re.compile(r"-NC-")
# OS/2 fsType's low bits say how a font may be embedded, and the least restrictive one set wins: this one
# alone means not at all.
EMBEDDING, RESTRICTED = 0x000F, 0x0002


@dataclass(frozen=True)
class Verdict:
    allowed: bool
    # The license's name where it's known, and why the cask can't ship under it.
    license: str | None = None
    reason: str | None = None
    # Whether someone has already said no, so there's nothing left to decide.
    denied: bool = False


@dataclass(frozen=True)
class Statement:
    """What one font says of its own license: name IDs 0, 13 and 14, and OS/2 fsType."""

    copyright: str = ""
    license: str = ""
    url: str = ""
    fs_type: int = 0

    @property
    def says(self):
        """Its license and URL, or its copyright line, where some fonts name a license instead."""
        return f"{self.license} {self.url}".strip() or self.copyright


def words(text):
    return YEARS.sub("year", re.sub(r"[\W_]+", " ", text.casefold()).strip())


def fingerprint(text):
    return hashlib.sha256(words(text).encode()).hexdigest()[:32]


@functools.cache
def ofl_body():
    return words(OFL_BODY.search(OFL_TEXT.read_text()).group())


@functools.cache
def reviewed():
    return json.loads(REVIEWED.read_text())


def licenses_of(token):
    """The names of the licenses the cask is allowed under in REVIEWED. A plain OFL file has no entry there."""
    entries = reviewed()["texts"].values()
    return {entry["license"] for entry in entries if entry["decision"] == "allow" and token in entry["casks"]}


def bars_name(token):
    """Whether the cask's license keeps its font's name off a changed copy, which a preview is and a web font
    could be."""
    return bool(licenses_of(token) & NAME_BARRED)


def noncommercial(token):
    """The cask's license, as people write it, if it isn't for commercial use, else None."""
    barred = next((name for name in sorted(licenses_of(token)) if NONCOMMERCIAL.search(name)), None)
    return barred and re.sub(r"^CC-([A-Z-]+)-(\d)", r"CC \1 \2", barred)


def is_plain_ofl(text):
    """Whether the text is the OFL and nothing more: its body unaltered, and beside it only boilerplate."""
    if not (bodies := OFL_BODY.findall(text)) or any(words(body) != ofl_body() for body in bodies):
        return False
    beside = OFL_BODY.sub("\n\n", text)
    paragraphs = (" ".join(paragraph.split()) for paragraph in re.split(r"\n\s*\n", beside))
    if not all(OFL_BESIDE.search(paragraph) for paragraph in paragraphs):
        return False
    return not TERMS.search(OFL_INTRODUCTION.sub(" ", " ".join(beside.split())))


def judge(token, text, decisions=None):
    """Whether the cask can ship under this license text."""
    if entry := (decisions or reviewed())["texts"].get(fingerprint(text)):
        name, decision = entry["license"], entry["decision"]
        if decision == "deny":
            return Verdict(False, name, f"{name}, which can't ship: {entry['why']}", denied=True)
        if decision == "undecided":
            return Verdict(False, name, f"{name}, undecided: {entry['why']}")
        if token in entry["casks"]:
            return Verdict(True, name)
        return Verdict(False, name, f"{name}, allowed for other casks but not yet for this one")
    if REPOSITORY.match(text):
        return Verdict(False, None, "its license is its GitHub repository's, which may not cover the fonts")
    if is_plain_ofl(text):
        return Verdict(True, OFL)
    return Verdict(False, None, "no one has reviewed this license text")


def families(text):
    return {name for name, pattern in FAMILIES.items() if re.search(pattern, text, re.IGNORECASE)}


def statement_problem(token, text, statement, decisions=None):
    """What's wrong with a font's own word on its license, against the text it ships with, or None."""
    allowed = (decisions or reviewed())["statements"].get(token, {}).get("says", [])
    if fingerprint(statement.says) in allowed:
        return None
    if statement.fs_type & EMBEDDING == RESTRICTED:
        return "a font forbids embedding (OS/2 fsType)"
    named = families(statement.says) or families(statement.copyright)
    # A copyright line that names no license says nothing about one.
    if named & families(text) or (not named and statement.says == statement.copyright):
        return None
    names = " and ".join(sorted(named)) or "a license of its own"
    return f"a font names {names} rather than the license it ships with"


def reserved_names(text):
    """The names a license, or a font's own word on it, reserves."""
    text = RESERVES_NONE.sub(" ", OFL_BODY.sub("\n\n", text))
    found = set(RESERVED_BEFORE.findall(text))
    for tail in RESERVES.findall(text):
        listed = NAMES_END.split(tail)[0]
        if quoted := QUOTED.findall(f"{listed} "):
            found.update(quoted)
        elif re.match(r"\s*[\"“”„'‘’<«]", tail) and (quoted := QUOTED.findall(tail)):
            # One with a full stop inside its quotes.
            found.add(quoted[0])
        else:
            found.update(re.split(r"[,/&<>\n]|\b(?:and|or)\b", listed))
    for pattern, names in NAMES_KEPT.items():
        if re.search(pattern, " ".join(text.split()), re.IGNORECASE):
            found |= names
    found = {" ".join(name.split()).strip(" .,:\"'“”‘’()<>*■•") for name in found}
    return frozenset(name for name in found if 2 <= len(name) <= 50 and name.isprintable() and "\ufffd" not in name)


@functools.cache
def spelled(name):
    """The name's words, however it writes them: Anonymous Pro and AnonymousPro-Bold both have "anonymous pro"."""
    return " ".join(re.sub(r"[\W_]+", " ", CAPITALS.sub(" ", name)).casefold().split())


def has_name(shown, name):
    """Whether one of a font's names has the reserved one: as whole words, or run into others where it's long enough
    not to turn up by chance."""
    name = spelled(name)
    run = name.replace(" ", "")
    return bool(name) and any(
        f" {name} " in f" {spelled(one)} " or (len(run) >= 6 and run in spelled(one).replace(" ", "")) for one in shown
    )


def names_allowed(token, decisions=None):
    """The reserved names the cask may have, spelled as spelled() does."""
    groups = (decisions or reviewed())["names"]
    return {spelled(name) for group in groups if token in group["casks"] for name in group["names"]}


def names_held(token, shown, reserved, decisions=None):
    """The reserved names among a cask's own that nobody has allowed it."""
    allowed = names_allowed(token, decisions)
    return sorted(name for name in reserved if spelled(name) not in allowed and has_name(shown, name))


def names_recorded():
    """Every reserved name in REVIEWED. Some are declared only in a font, so no license in LICENSES has them."""
    return {name for group in reviewed()["names"] for name in group["names"]}


def names_problem(names):
    listed = " and ".join(f'"{name}"' for name in names)
    return f"its name has {listed}, which a license reserves: allow it if it's the maker's own or has permission"


def names_reserved_in_catalog():
    """Every name that a license in LICENSES reserves, and those in REVIEWED."""
    return names_recorded().union(*(reserved_names(path.read_text()) for path in LICENSES.glob("*.txt")))


def names_held_in_catalog():
    """The reserved names that each cask in the catalog has and nobody has allowed, going by the licenses in LICENSES
    and the fonts' PostScript names. build reads every name in the fonts themselves."""
    reserved = names_reserved_in_catalog()
    google = {entry["token"] for entry in json.loads(LOCK.read_text())["casks"] if "google" in entry["source"]}
    casks = [cask for cask in json.loads(CATALOG.read_text())["casks"] if cask["token"] not in google]
    held = {cask["token"]: names_held(cask["token"], cask["assets"], reserved) for cask in casks}
    return {token: names for token, names in sorted(held.items()) if names}


def problem(token, text, statements=(), decisions=None):
    """Why the cask can't ship, as a Verdict that isn't allowed, or None when it can. `statements` are its fonts'."""
    if not (verdict := judge(token, text, decisions)).allowed:
        return verdict
    for statement in statements:
        if reason := statement_problem(token, text, statement, decisions):
            return Verdict(False, verdict.license, reason)
    return None


def keep_for_review(token, text, statements=(), names=()):
    """Puts what there is to read about an undecided cask into UNDECIDED."""
    UNDECIDED.mkdir(parents=True, exist_ok=True)
    (UNDECIDED / f"{token}.txt").write_text(text)
    if doubtful := [asdict(statement) for statement in statements if statement_problem(token, text, statement)]:
        path = UNDECIDED / f"{token}.fonts.json"
        path.write_text(json.dumps(doubtful, ensure_ascii=False, indent=2) + "\n")
    if names:
        (UNDECIDED / f"{token}.names.json").write_text(json.dumps(names, ensure_ascii=False, indent=2) + "\n")


def undecided_names(token):
    """The reserved names the last build held the cask for, less any allowed since."""
    path = UNDECIDED / f"{token}.names.json"
    allowed = names_allowed(token)
    return [name for name in json.loads(path.read_text()) if spelled(name) not in allowed] if path.is_file() else []


def undecided_statements(token):
    path = UNDECIDED / f"{token}.fonts.json"
    return [Statement(**statement) for statement in json.loads(path.read_text())] if path.is_file() else []


def catalog_problems():
    """Every cask in the catalog whose license isn't allowed, by token, with why."""
    problems = {}
    for token in sorted(cask["token"] for cask in json.loads(CATALOG.read_text())["casks"]):
        path = LICENSES / f"{token}.txt"
        if not path.is_file():
            problems[token] = "it has no license in Licenses/"
        elif found := problem(token, path.read_text()):
            problems[token] = found.reason
    return problems


def check():
    if problems := catalog_problems():
        print(f"{len(problems)} casks in the catalog have a license that isn't allowed:")
        for token, reason in problems.items():
            print(f"  {token}: {reason}")
        print("Read each in Licenses/, then `scripts/license_policy.py allow` it, or rebuild the fonts without it.")
        return 1
    print("Every cask in the catalog has a license that's allowed")
    return 0


def waiting():
    """The casks in UNDECIDED that still need a decision, by token, with why each is there."""
    found = {
        path.stem: problem(path.stem, path.read_text(), undecided_statements(path.stem))
        for path in sorted(UNDECIDED.glob("*.txt"))
    }
    reasons = {token: verdict.reason for token, verdict in found.items() if verdict and not verdict.denied}
    for token, verdict in found.items():
        if not verdict and (names := undecided_names(token)):
            reasons[token] = names_problem(names)
    return dict(sorted(reasons.items()))


def record(token, decision, name, why):
    """Puts a decision about the cask's license in REVIEWED, and about what its fonts say where that differs and the
    reserved names it has."""
    paths = [directory / f"{token}.txt" for directory in (KEPT, UNDECIDED, LICENSES)]
    if not (path := next((path for path in paths if path.is_file()), None)):
        sys.exit(f"{token} has no license in {LICENSES.name}/ or {UNDECIDED.relative_to(ROOT)}/")
    text, decisions = path.read_text(), json.loads(REVIEWED.read_text())
    known, today = decisions["texts"].get(fingerprint(text), {}), date.today().isoformat()
    plain = is_plain_ofl(text) and not REPOSITORY.match(text)
    if not (name := name or known.get("license") or (OFL if plain else None)):
        sys.exit("Give the license's name with --name")
    if decision == "deny" and not (why := why or known.get("why")):
        sys.exit("Say why with --why")
    names = undecided_names(token) or names_held_in_catalog().get(token) if decision == "allow" else None
    if names and not why:
        sys.exit(f"{names_problem(names)}. Say which with --why")
    # A plain OFL file needs no entry to be allowed; only what the fonts say, and the names they have, do.
    # Nor does a text that's already allowed for the cask, when it's held for its name alone.
    settled = bool(names) and judge(token, text, decisions).allowed
    if decision == "deny" or not (plain or settled):
        # Casks sharing the text stay on its entry only while the decision is the same one.
        casks = known["casks"] if known.get("decision") == decision else []
        entry = {"license": name, "decision": decision, "read": today, "casks": sorted({*casks, token})}
        if why := why or (known.get("why") if known.get("decision") == decision else None):
            entry["why"] = why
        decisions["texts"][fingerprint(text)] = entry
    if decision == "allow" and (said := undecided_statements(token)):
        entry = {"read": today, "says": sorted({fingerprint(statement.says) for statement in said})}
        decisions["statements"][token] = entry | ({"why": why} if why else {})
    if names:
        decisions["names"].append({"casks": [token], "names": names, "read": today, "why": why})
    save(decisions)
    print(f"{token}: {decision} {name}")


def save(decisions):
    texts = dict(sorted(decisions["texts"].items(), key=lambda item: (item[1]["casks"], item[0])))
    statements = dict(sorted(decisions["statements"].items()))
    names = sorted(decisions["names"], key=lambda group: (group["casks"], group["names"]))
    decisions = {"texts": texts, "statements": statements, "names": names}
    REVIEWED.write_text(json.dumps(decisions, ensure_ascii=False, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("check", help="fail if the catalog lists a cask whose license isn't allowed")
    listing = commands.add_parser("list", help="list the casks the last build left out until someone decides")
    listing.add_argument("--markdown", action="store_true", help="as a Markdown list, for the pull request")
    commands.add_parser("unread", help="list the allowed licenses that still want a person's reading")
    for decision in ("allow", "deny"):
        command = commands.add_parser(decision, help=f"{decision} a cask's license, having read it")
        command.add_argument("token")
        command.add_argument("--name", help="the license's name, its SPDX identifier where it has one")
        command.add_argument("--why", help="why, which deny needs")
    arguments = parser.parse_args()
    if arguments.command == "check":
        return check()
    if arguments.command == "list":
        for token, reason in waiting().items():
            print(f"- `{token}`: {reason}" if arguments.markdown else f"{token}: {reason}")
    elif arguments.command == "unread":
        for entry in reviewed()["texts"].values():
            if entry["decision"] == "allow" and not entry["read"]:
                print(f"{', '.join(entry['casks'])}: {entry['license']}. {entry.get('why', '')}".rstrip())
    else:
        record(arguments.token, arguments.command, arguments.name, arguments.why)
    return 0


if __name__ == "__main__":
    sys.exit(main())
