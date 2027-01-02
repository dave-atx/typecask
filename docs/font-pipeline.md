# The font pipeline

`scripts/build-catalog.py` turns Homebrew's font casks and Google Fonts into what the app ships. It
works in two steps, so that a build is repeatable: `lock` decides what to ship and pins where each cask
comes from, and `build` builds everything from that lock.

`build` writes into `Typecask/`:

| Path | What it is |
| --- | --- |
| `Catalog.json` | gallery metadata: each cask's design style, versions, description, popularity and pack |
| `Previews/` | fonts subset to the gallery's sample text, so the gallery renders before anything is installed |
| `Licenses.deflate` | every cask's license, one JSON object by token, raw-deflated |
| `Fonts.xcassets/` | the fonts themselves, tagged for On-Demand Resources (several GB, gitignored) |

and the same licenses as text into `Licenses/` at the root, outside the app, so a fonts pull request
shows what changed in them. The app carries them compressed: 2,000-odd text files, most of them the
same OFL, took 20 MB on a device, where the one file takes 0.5 MB.

These are generated, so don't edit them by hand: change the script and rebuild. Both copies of the
licenses are committed, so CI runs `scripts/build-catalog.py check-licenses`, which fails if
`Licenses.deflate` isn't what `Licenses/` deflates to, or if any cask's license or name isn't
[one that's allowed](#which-licenses-ship).

## Lock

```sh
./scripts/build-catalog.py lock
```

`lock` writes `fonts.lock.json`, and takes under a minute. The line-up is Homebrew's 1,000
most-installed font casks (`--count`), and every cask tied with the last of them so a tie doesn't decide
who drops out, plus every Google Fonts family (`--google-top N` for only the most popular N). A cask
Homebrew has disabled, or deprecated as discontinued, is left out wherever it would rank; when Homebrew
names a replacement, the replacement takes its installs (Iosevka Comfy's go to Aporetic). So is a Google
family that Google classifies as Symbols (barcodes, Linefont, Wavefont, Noto's music and symbol fonts),
bar the Symbols collection's (`SYMBOL_CASKS`: Redacted, Flow, Yarndings). Popularity and categories come from `fonts.google.com/metadata/fonts`, which is public
and needs no API key. Each Google family is matched to a cask by its specimen homepage, then by the
google/fonts directory the cask checks out, then by name, since fonts that began elsewhere, like Inter
and JetBrains Mono, keep their upstream homepage. `EXTRA_CASKS` adds a font Homebrew has no cask for
yet, as Geist Serif was the day it came out, in the shape of Homebrew's API, and `lock` says when
Homebrew has one of its own, for the entry to go. Several are the originals behind Nerd Fonts casks, from
the copies Nerd Fonts keeps unpatched beside their licenses in `src/unpatched-fonts`: a `.git` source with
an `only_path` is fetched as a partial, sparse checkout of that directory, so the gigabytes of patched fonts
around it never download. A `revision` in `url_specs` pins a commit outright, as Droid Sans Mono's last one
in google/fonts. `FAMILY_CASKS` makes a cask of another family a Homebrew cask installs, as DejaVu Sans Mono
from `font-dejavu`, at lock time from that cask, so it follows its version.

Most casks are files in github.com/google/fonts, so the lock pins those by the git tree of their
family's directory at one google/fonts commit, and builds read them from a single sparse clone. The rest
are pinned by URL and SHA-256: Homebrew's own hash where it has one, and for a `:no_check` cask the
hash of what was there when the lock was written, with the file kept in `.cache/downloads/`.

Some Google families, 45 so far, are ahead of google/fonts in their own project's releases.
`scripts/upstreams.json` pins each of those to a release, by URL and SHA-256, after comparing it with
Google's copy by hand: characters, letter widths, line height, names, and license. `lock` builds them from
there, and from google/fonts if the release can't be had. A newer release isn't taken by itself; the fonts
pull request lists it, and any of these that google/fonts has changed since, under Upstream releases to
review (`scripts/upstreams.py list`).

Everything that depends on the network is decided here. `lock` downloads each Google family's upstream
release fresh, and falls back to google/fonts when it no longer matches Homebrew's hash or can't be
had at all (PT Sans from paratype.com, say). Every other download that's new or changed since the last
lock is fetched and checked too, and kept for the build; one that can't be had or doesn't match leaves
the cask at its previous pin, listed as kept at its locked version, so a host that's down holds back an
update instead of dropping a font.

Each cask is dated `updated`, for the app's Recently Updated sort, by when its source was published: Google's
`lastModified` for a family in google/fonts, the GitHub release's date (or the tag's, or the last commit to a
branch's file), and otherwise the download's `Last-Modified` header. A release's date is the whole release's,
so a repository that ships several families dates them all when it changes one, as Geist's does. The date is
looked up only when the source changes and kept otherwise. A source that doesn't say is null the first time
(about 25 casks), rather than every one of them reading as updated the day the dates began; when one of those
changes later, the lock that sees it dates it that day.

Each is also dated `added`, for the Recently Added sort, by when it joined the catalog: 1.0's release for the
fonts that came with it, and otherwise the date of the lock it was first built from. `lock` copies the date from
`Catalog.json`, so a cask that's locked but can't ship yet has none until it does.

The lock lists casks by token, each with its `rank` in the line-up: Homebrew's casks by installs (ties by token), then
the Google families by Google's popularity. `build` goes through them by rank, and when two casks carry
the same face, the higher-ranked one keeps it (Red Hat Display's faces go to `font-red-hat-display`,
not `font-redhat`). `Catalog.json` lists casks by token too; the app and the site sort them by their
own `popularity` and `trending`. Token order keeps a week's new install counts to a line or two per
entry in a fonts pull request, rather than moving most entries in both files.

## Build

```sh
./scripts/build-catalog.py build                       # every cask in the lock
./scripts/build-catalog.py build --fonts font-roboto   # font assets only for the casks named
./scripts/build-catalog.py try font-fira-code font-roboto   # just these casks, into .cache/try/
```

`try` is for working on the pipeline: it builds only the casks named, from the lock, and prints what each
built into, without the hours a full build takes. The debug build's casks (`scripts/debug-fonts.py`) are
chosen to cover the cases worth checking. `try --apply` also copies their previews and fields into
`Previews/` and `Catalog.json`, to look at them in the simulator; that leaves the app's generated files
half rebuilt, so restore both with git afterwards and never commit them. `try` also takes a cask from
`EXTRA_CASKS` that the lock doesn't have yet, and `--apply` adds a cask the catalog lacks, with its license
and its fonts in `DebugFonts.xcassets`, so it can be installed in a debug build before any release carries
it. Run `scripts/debug-fonts.py` first, since it replaces that catalog.

Each cask builds into `.cache/built/<token>/<key>`, keyed by its locked source and `PIPELINE_VERSION`,
so a cask whose source hasn't changed isn't downloaded and subset again. The key includes a license kept
by hand, too, so adding one retries the cask it's for. Bump `PIPELINE_VERSION` when a change alters what a
cask builds into, and `SKIP_VERSION` when a change could
rescue skipped casks. Downloads already in Homebrew's cache are used, checked against the locked hash.

A download comes from what `lock` kept, then the mirror (below), then its host. curl retries every
error five times, and casks that still fail are tried again one at a time once the rest are built.
Casks with no license anywhere are skipped and remembered; a cask that fails even so is retried next
run. Where a download has no license, `build` looks in the family's google/fonts directory and then in
its GitHub repository, through the API. Set `GITHUB_TOKEN` before a large build: the API allows 60
requests an hour unauthenticated and 5,000 with a token.

A face has coding ligatures when HarfBuzz shapes at least `CODING_LIGATURES_MIN` of `CODING_LIGATURES`
(`->`, `!=`, `===` and the like) differently with `liga`, `calt` and `clig` off: Fira Code and most coding
faces build them from contextual alternates, which only shaping both ways finds. Sequences of
punctuation only, since a cursive face's alternates join `www` and nearly every text face has `fi`. The
catalog marks such a cask `ligatures`, and a Latin one's sample ends with the sequences in place of the
brackets, so its card and page show them.

A Google family also takes its description, and its design style from Google's category, from its
google/fonts metadata. The description is `DESCRIPTION.en_us.html`, or `article/ARTICLE.en_us.html` where
that file is empty. A cask built from google/fonts that Google's metadata doesn't list, like Open Sans
Hebrew, takes its description from the directory its source names, and `DESCRIPTION_DIRECTORIES` lends a family
with no description of its own a sibling's, as Kumar One's covers Kumar One Outline.

A Nerd Font cask with no description gets one from `describe_patched()`: a line saying it's
its original with the icons added, then the original's description where the catalog has that cask.
It runs after every other description is in place, so describing an original describes its variants too.
Every Nerd Fonts cask names the patcher's repository as its homepage, so `describe_patched()` gives it the
original's instead, the paired or same-named plain cask's, and the build warns about one without a plain cask.

Every other cask's description is drafted by `scripts/descriptions.py`: `gather` fetches each undescribed
cask's GitHub README and homepage into `.cache/descriptions/`, minus code, badges, and install and license
sections, and `draft` has Claude Sonnet summarize, through `claude -p` and Claude Code's sign-in, each into `scripts/descriptions.json`, which is reviewed by
hand before it's committed. `draft` never replaces an entry already there, and a null description marks a
cask with no usable English source. The catalog takes a drafted description only where google/fonts has
none, so it costs no rebuild. The Sunday fonts run drafts for any new cask after its build and builds
again when it did, so the draft arrives in the fonts pull request for review; it needs the
`CLAUDE_CODE_OAUTH_TOKEN` secret, from `claude setup-token`, and skips drafting without it. Either way the Checks workflow runs `scripts/descriptions.py check`, which fails
while a shipped cask has neither a description nor an entry in `scripts/descriptions.json`, and the fonts
pull request lists any such casks under Missing descriptions. Google's metadata still lists six old Edu names, like Edu VIC WA NT Hand, with no
files behind them; those families are in the catalog under their current names.

### Home pages

Homebrew gives a Google family its page on fonts.google.com as its homepage. `scripts/homepages.json` has the
original project's instead, for the app's and the site's Homepage links: the font's own site, or else the
repository it's made in. `scripts/homepages.py draft` adds an entry for each family without one, from the family's
`METADATA.pb` and GitHub, following Google's forks to the repository they came from, and the file is reviewed by
hand: a site can change hands, and a copyright line can name the font a design began as. `null` keeps Google's page. The
build reads the file as it assembles the catalog, so it costs no rebuild; `build-catalog.py homepages` puts it into
`Catalog.json` alone. The fonts pull request lists new families under Home pages to review. The site links
Google Fonts through `googleFamily`, whatever the home page.

### Finer styles

`scripts/finer-styles.json` says what's in each of the app's finer styles, like Geometric and Blackletter: the
google/fonts tags that put a family there, at `FINER_STYLE_MIN_SCORE` or more of 100, then fonts to `add`, for those
Google doesn't list or tag, and to `leave` out, whose tag didn't fit once they were looked at. Noto's fonts for other
scripts are in none: they share Noto Sans's and Noto Serif's Latin letters, and would fill the lists. `build` reads
the tags at the commit the lock pins, so there's nothing to lock and no rebuild; `build-catalog.py finer-styles` puts
them into `Catalog.json` alone, and warns about any font the file names that the catalog doesn't have. A new style
needs a case in `Typecask/FinerStyle.swift` too; the app ignores one it doesn't know.

### Foundries and designers

Each cask's `foundries` and `designers`, which the app and the site browse by, come from `scripts/makers.json`
as the catalog is assembled, so curating them costs no rebuild. Google Fonts credits its families with one list
of people and foundries together; a name `makers.json` lists under `foundries` is a foundry, and any other is a
person. `aliases` folds one maker's spellings together (Botio and Botjo Nikoltchev, AsiaSoft Inc and AsiaSoft
Inc.). The manufacturer a family's font names adds a foundry `makers.json` already knows, which credits Roboto
to Google. Google's own list, in its order, stays in the record as `descriptionBy`, which credits a Google
description.

Every other cask has an entry of its own under `casks`, checked by hand: the license's copyright line, the
README, and the name table are the evidence, and `{}` gives no credit where none of them says. A build of
another font credits whoever made the build, not the original's designer: Aporetic and Adwaita Mono don't credit
Belleve Invis, who made the Iosevka they're built on. A cask with no entry yet takes its makers from its primary
face's name table, which each build records as `credits`, and the
fonts pull request lists it under Makers to review (`scripts/makers.py list`) until it has one. A Nerd Font
version takes the makers of the cask it patches.

Google credits its Noto fonts only to itself, so `noto` in `makers.json` is a rule for them all. Each has
Google as a foundry, Monotype where its name table names it, and any other given as manufacturer. Its designer is whichever
of Steve Matteson, Jelle Bosma, and Patrick Giasson the name table names; where it names only Monotype's team, that's
Bosma for the Indic scripts listed there and Matteson for the rest. One whose name table names someone else gets
no designer, and the pull request lists it until it has an entry under `casks`.

A full build loads thousands of fonts and has used over 20 GB of memory. Run it under the memory cap:

```sh
python3 scripts/memcap.py 14 scripts/publish-fonts.sh build
```

### Reproducibility

The same lock must produce byte-identical `Catalog.json` and previews on macOS or Linux. Sort with an
explicit tie-break, don't let set iteration order reach the output, open fonts with
`recalcTimestamp=False`, and hash with `hashlib` (`hash()` is seeded per run). To check, build twice with different
`PYTHONHASHSEED` values and compare.

## What a release ships

- **Files.** A cask's variable font where it has one; otherwise the Regular, Italic, Bold and Bold
  Italic of a single family, the primary face's. Both are read from the fonts' own tables (`fvar`, and
  the typographic family and subfamily names), not their filenames, which follow no one scheme:
  Charter's `Charter Bold.otf` and Linux Libertine's `LinLibertine_RBah.ttf`. The primary face's
  file always ships, though Terminus calls its Regular "Medium". Nerd Fonts' Mono and
  Propo spacing variants are left out, and so is any file over 100 MB (CJK collections and Iosevka
  SuperTTCs), so a cask made only of those is left out of the catalog. `REPACKAGED` locks such a cask
  from an upstream package of the same release with each style in a file of its own, as plain Iosevka
  is locked from its PkgTTF zip rather than Homebrew's SuperTTC, and Sarasa Gothic from the package of one of
  its families, Sarasa Mono SC. One whose files have moved since Homebrew's cask named them, as Luciole's have,
  is there too. A cask's other families ship only as
  casks of their own, from `FAMILY_CASKS`: DejaVu Sans Mono, Bitstream Vera Sans Mono, Adwaita Mono,
  Liberation Mono and its Nerd Font, Liberation Serif, TeX Gyre Heros Cn, Iosevka Term and Term Slab, Monaspace's Argon, Krypton, Radon, and Xenon, and the Nerd Font versions of its
  Krypton, Radon, and Xenon. A cask Homebrew names after the
  whole, like Monaspace, which ships Neon, or Sarasa Gothic, gets its family's name from `CASK_NAMES`.
- **Complete families.** A cask in `COMPLETE_FAMILIES` with no variable font ships every style of the primary
  face's typographic family instead of the core four, its widths too where they share the family name, as
  Monaspace's do. A document made with the whole family asks for its Light or Medium by PostScript name, and a
  variable version often names them differently, as IBM Plex Sans's do. The list is kept by hand: popular
  families that stay small. An entry changes that cask's build key alone, so try it with `try` first, and
  compare the files with the cask's.
- **The primary face** is the one the gallery previews and the app checks to see whether a cask is
  installed: a text face rather than a math one, upright, Regular, nearest 400 in weight, normal
  width, not a family named Mono beside others (Liberation Mono), then the shortest family name.
- **Previews** are the primary face subset to the sample, keeping only the OpenType features Core
  Text applies by default and no hinting, which Core Text doesn't use: every feature kept every
  stylistic alternate, and Iosevka's preview came to 1,900 glyphs. A variable font is instanced at
  its Regular, whatever its default: Fira Code's is Light. A face for another script is previewed
  in it, from the same list of lines `ApplePreviewRenderer` uses, with the Latin sample on the next
  line where it has Latin letters too; a face that draws none of them, an icon, emoji or music font,
  is skipped as having nothing to preview. A face's script is the family's `primary_script` in
  google/fonts, where it has one, else read from the face: the one script it covers besides Latin, if
  it has no Greek or Cyrillic (Tahoma and Open Sans, with Hebrew or Thai beside those, are Latin
  faces), or CJK where it has thousands of ideographs. A CJK face's region comes from its name (Noto
  Sans CJK JP and KR carry the same characters), then its OS/2 code pages, then its kana or hangul.
  `Catalog.json` and `AppleFonts.json` record that script as `script`, an ISO 15924 code (`Latn` for
  a Latin face), and the scripts the filter lists the face under as `scripts`: every one it covers,
  except that Latin, Greek and Cyrillic count only for a face whose own script is Latin or that one.
  Noto Sans CJK and D2Coding carry Latin to set beside their own, and aren't Latin fonts.
  `LATIN_TOO` holds the exceptions, Poppins and Teko, which google/fonts calls Devanagari. The rule
  applies as `build` assembles the catalog, so changing it needs no rebuild.
- **Heavy niche casks** are left out entirely: those over 10 MB that cost more than 0.1 MB per yearly
  install, which is Iosevka's stylistic sets, the rarer Maple Mono builds and a handful of CJK families.
  Google families are exempt, since Homebrew undercounts fonts most people get from Google. Set
  `MAX_MB_PER_INSTALL` to move the line, or leave it empty to ship everything.
- **A family Apple offers is Apple's alone.** `build` skips a cask whose name, Homebrew's or Google's,
  is one of the families in `AppleFonts.json`, or that ships one's preview face, as `font-stix` ships
  STIX Two Text. Catamaran and the PT, Baloo and Tiro families are listed once, as Apple's.
- **A cask with nothing to install isn't listed**, so the gallery never offers one it can't
  install. Only a local `build --fonts` lists casks without their fonts, as "Fonts not included in
  this build".
- **Licenses.** A cask ships only with a license, and only one that allows redistributing the font.
  `EXCLUDED` in `build-catalog.py` holds the casks that don't: Apple's own fonts, Input, which is
  free for personal use only, Consolas, which isn't Eugene Ching's to license, and the GPL and AGPL
  families, whose terms conflict with the App Store's. Satoshi is there too, and `EXCLUDED_HOSTS` keeps
  out any cask that downloads from Fontshare: ITF's Free Font License doesn't allow redistributing its
  fonts through an app. `build` skips them too, so a cask added to
  `EXCLUDED` stops shipping at the next build even from a lock written before. Every other license has to pass
  [the policy](#which-licenses-ship). A download with no license file `build` can find, or without the whole
  license, takes one kept by hand in `scripts/licenses/casks/TOKEN.txt`, copied from the font's own project and
  saying where from, ahead of the download's own, google/fonts and the GitHub API: Meslo LG and Meslo LG DZ,
  Monoid, Envy Code R, Monofur, Zed Mono and Zed Sans, Droid Sans Mono, Luciole, Aganè, Aganè S, the TeX Gyre
  text fonts, and Pragmasevka and its Nerd Font. Droid Sans Mono's and Meslo LG's Nerd Fonts came with only Apache's notice, Nordwand Mono and
  Plangothic with the MIT license of their code, for fonts under the OFL, and I.Ming with its license eleven times.
  `EXCLUDED` holds Heavy Data's Nerd Font too, freeware that doesn't say it may be redistributed, and three changed
  copies that kept [a name their originals' licenses reserve](#which-licenses-ship): Awesome Terminal Fonts,
  AurulentSansM Nerd Font, and Moralerspace.
- **Duplicates.** `EXCLUDED` also has the casks whose fonts another cask already ships: DejaVu Sans, Red Hat, and
  Monocraft's Nerd Font, which has plain Monocraft's PostScript names.
- **Powerline versions.** `POWERLINE` keeps out every cask with the Powerline symbols patched in, Microsoft's
  Cascadia Code PL and Cascadia Mono PL among them: Nerd Fonts took over that patching, so each original's
  Nerd Font, or Cascadia's NF, has the same symbols and more.
- **Fonts the App Store rejects.** `LEFT_OUT_FILES` leaves out a cask's files by name prefix where the App
  Store's font validation fails them and re-saving doesn't help, which moves the primary face to one that
  passes: GohuFont Nerd Font ships its uni11 face, since its GohuFont 11's bitmap strike is malformed. EB
  Garamond has an entry for another reason: its 8-point size draws its fraction slash as an empty glyph, so
  the 12-point size ships. An entry changes that cask's build key alone. See [checking
  fonts](releasing.md#check-the-fonts).

### Which licenses ship

`scripts/license_policy.py` decides, from the license texts and the fonts' name tables alone, so the same files
always get the same answer. Nothing ships by default. `build` leaves out a cask whose license isn't allowed, and
`check-licenses` fails on one in the catalog.

A license passes if it's the OFL 1.1 word for word, with nothing beside it but copyright lines and the usual
introduction, as it is for nine casks in ten. Any other text needs an entry in `scripts/licenses/reviewed.json`,
by a hash of its words, naming the license, the decision, and the casks it's for. So a license that changes is
held for a new decision, though a new year in a copyright line isn't a change. A license from the GitHub API
always needs an entry, even the OFL, since it's the repository's and can't say whether it covers the font files
beside it. The API gives one license per repository, so `build` also looks for a second one named for the fonts,
like Nordwand Mono's `LICENSE-FONT.txt`, and puts it after the first for whoever reads them. The fonts' own then
goes in `scripts/licenses/casks/`.

`build` also compares what every font says of its own license, in its name table, with the one it ships with. One
that names a different license, or forbids embedding in its OS/2 `fsType`, is held too. `statements` in
`reviewed.json` lists the ones that are known and fine, such as Cardo, whose one style still has its old terms.

A license can also reserve a font's name, which a changed copy can't keep without its maker's permission. Awesome
Terminal Fonts, AurulentSansM Nerd Font and Moralerspace shipped that way until December 2026. Nothing in a font says
whether it's a changed copy, so a cask with a reserved word in its name is held until `names` in `reviewed.json` says
why it may have it: it's the maker's own font, or has the maker's permission, with a link to it. `build` compares
every name in the fonts with every name that any cask's license or fonts reserve, since a changed copy can leave the
original's out of its own license. `check-licenses` does the same from the catalog's PostScript names and `Licenses/`.
Google's fonts are left out of this, since Google arranges names with their makers. A name declared in no license or
font here can't be caught. The Nerd Fonts of Ubuntu's fonts stay by Dave's decision: Ubuntu's license wants
"derivative" in a changed copy's name, which Nerd Fonts leaves out.

A cask that's held goes under **Licenses to review** in the fonts pull request, with its license, what its fonts say
and the reserved names it has in `scripts/licenses/undecided/`. If it shipped before, the pull request is a draft. One
that's left out for its size anyway isn't listed until it's popular enough to ship. Read the text, then:

```sh
scripts/license_policy.py allow font-name --name OFL-1.1 --why "The MIT license after it covers its scripts."
scripts/license_policy.py deny font-name --name GPL-2.0-only --why "The App Store's terms conflict with the GPL."
```

`allow` covers the reserved names too, and then needs a `--why`. A cask that can't have its name goes in `EXCLUDED`,
since `deny` is for a license's text, which other casks can share.

An allowed cask ships from the next build. `scripts/license_policy.py unread` lists allowed licenses that still
want reading.

Some licenses ask for something more, which `build` does from the license's name in `reviewed.json`:

- **Creative Commons** licenses ban technical restrictions that keep people from what the license allows. They
  ship: Install on Mac hands anyone a font's files, so nothing keeps them from it. Dave decided this in December
  2026 for 437 Plus, BigBlue Terminal, Luciole, and OpenDyslexic's Nerd Font. The GPL is different, since the App
  Store's terms themselves are the conflict.
- **Noncommercial** ones (`-NC-` in the name) ship labeled. `label_noncommercial()` starts the font's description
  with "For personal use only", which the app and the site both show. xkcd and xkcd Script are the two.
- **IPA's and OFL 1.0** keep the font's name off a changed copy, in its file name too. `preview_name()` names those
  previews by a hash of the cask, and `web-fonts.py` publishes those fonts as they came rather than as WOFF2.

### Asset packs

Apple caps an app at [1,000 asset packs](https://developer.apple.com/help/app-store-connect/reference/app-uploads/on-demand-resources-size-limits)
and 70 GB of hosted On-Demand Resources. Each On-Demand Resources tag becomes one pack (font data
doesn't slice by device the way images do), so `build` gives each cask of 1 MB or more its own tag and
spreads smaller casks across 450 shared tags by a hash of the token, 900 packs at most. A cask keeps its
pack as others come and go, which keeps a fonts pull request's diff to what changed. The tag is the
`pack` field in `Catalog.json`. Installing a cask downloads its pack-mates too, a few hundred KB extra,
but registers only its own fonts.

Each cask's fonts go in their own asset catalog group, which needs its own `Contents.json`: without it
`actool` silently leaves the pack empty, and installing fails with "could not be found in an asset
catalog". Debug builds embed the asset packs in the app, so On-Demand Resources work in the simulator
without Xcode hosting them.

## Publishing fonts

Every app build needs the font files in the archive, since On-Demand Resources only hosts what was
uploaded. They're built once, attached to a GitHub release, and pinned in `Typecask/FontsAsset.json`
by the **Fonts** workflow (`.github/workflows/fonts.yml`), which runs early on Sundays or from the Actions
tab:

1. **build** (Ubuntu) runs `lock` unless told not to, then `scripts/publish-fonts.sh build` and
   `archive`. Built casks are kept in the Actions cache, so only casks whose source changed are
   downloaded and subset.
2. **verify** (macOS) checks every font in the archive and the previews with `scripts/check-fonts.sh`, as
   App Store Connect will, then unpacks a spread of casks and runs the UI tests on them in the simulator:
   installs, an uninstall, an update, an update that adds missing styles, a license, and a font iOS already
   has.
3. **publish** attaches the archive to a `fonts-YYYYMMDD-N` release, writes the pin, and opens a pull
   request with the lock, catalog, previews, licenses and pin, against the branch the run started
   from. Merging it into main is the release; the next app build ships it. Started from another
   branch, the run rebuilds the fonts for that branch's pipeline changes, so they merge together.
   The repository has to allow GitHub Actions to create pull requests. A scheduled run skips this job
   when `scripts/fonts-changed.py` finds nothing new: the catalog and the other generated files are the
   same, and the lock differs only in its ranks, order, dates or `left`. A run started by hand always
   publishes, unless told not to.

The release notes and the pull request both say which casks were added, removed, updated to a new
version or rebuilt into different files, compared with main as it is when the run publishes.
`scripts/fonts-changelog.py [BASE]` writes that from `Catalog.json` against the one at `BASE` (default
`HEAD`), and gives each removal its reason: why it left the line-up, which `lock` records in the lock's
`left` (retired by Homebrew, below the cut, excluded, its cask gone), or failed, skipped, trimmed
or overlapping another cask in the `.cache/build-report.json` that `build` writes. Run it after a local
build to see what a release would change. A cask that shipped before and failed to build this time
leads them with a warning, and the pull request opens as a draft, so a release only loses a font when
someone has decided it should.

Locally, the same steps:

```sh
scripts/publish-fonts.sh build     # everything from fonts.lock.json
scripts/publish-fonts.sh archive   # .cache/fonts-YYYYMMDD.tar.zst
# build the app and try installs in the simulator, then:
scripts/publish-fonts.sh upload    # attach that archive to a release and write the pin
```

`upload` refuses if any cask's `assets` or `pack` in `Catalog.json` differ from what `build` recorded
beside the archive, and refuses an archive over 1.9 GiB (GitHub caps a release asset at 2 GiB). Commit
the lock, `Catalog.json`, `Previews/`, `Licenses.deflate`, `Licenses/` and the pin together. `scripts/fetch-fonts-asset.sh`
downloads the pinned archive for an app build, checks its hash, and refuses to continue if its casks
don't match the ones `Catalog.json` says are installable. Without a pin it builds the casks named in
`TYPECASK_CASKS` from the lock instead.

### Web fonts

Once it publishes a release, the Fonts workflow starts **Web Fonts** (`.github/workflows/web-fonts.yml`),
which runs `scripts/web-fonts.py` on the release's archive: each face as WOFF2, named by a hash of its
bytes, and a manifest of each cask's faces, axes, named styles and Try It Out text, put in the `typecask-fonts` R2
bucket that fonts.typecask.app serves. The site's Try It Out reads them.

A web font is the font packed smaller and nothing else, since the OFL lets a pure conversion keep the font's name
where a changed copy can't. The script unpacks each one and compares it with the original, every table's bytes and
every glyph, and fails it on a difference. A font whose license keeps its name off any other version, like IPA's,
goes up as the TrueType file it came as.

Each cask goes up to R2 as soon as it's converted, filed (`cache/`) under a hash of its files, so a run
that fails or times out keeps its work: run it again and it picks up where it stopped, and any later
release converts only the casks whose files changed. The first run over every cask takes an hour or two.
Runs go one at a time, and each cask prints a line as it finishes, with a count and about how long the
rest will take. A font that can't be converted, or changes when it is, is a warning and goes without Try It Out; more than 25
and the run fails without publishing the manifest. Run it by hand for an older release:

```sh
gh workflow run web-fonts.yml -f tag=fonts-20261117-38
```

### Family downloads

The app ships a family's core styles, but someone at a computer wants all of it. The same workflow's second job runs
`scripts/family-zips.py`, which zips every font file each cask installs, byte for byte as its makers released it, with
its license and a Read Me, and puts them in the `typecask-downloads` R2 bucket that downloads.typecask.app serves,
with a manifest the site reads. A family that's one OFL file, with its copyright and license inside, is there as that
file too. A zip over 250 MB isn't kept, about 7 GB are, and the site links the makers of the rest.

The license policy reads every file in the zip, so a cask can have fonts in the app and no zip: three of
Inconsolata Go Nerd Font's files name the Apache license, where the rest are under the OFL. The run lists each as a warning. A denied license takes the zip out of the next
manifest, and its file stays in the bucket until someone deletes it.

The job runs once the `R2_DOWNLOADS_BUCKET` variable names the bucket and the workflow's R2 token can write to it. It
reads the lock and catalog from the commit that pins the release, wherever that is: the fonts pull request, a
`release-*` tag, or main. Like the web fonts it keeps what each cask made (`cache/`), so a later run makes only what
changed. The bucket only grows; past `R2_DOWNLOADS_MAX_GB`, 40 unless the variable says otherwise, uploads fail.

### Font data

The workflow's third job runs `scripts/font-data.py` on those zips, for what a catalog entry doesn't have: every style's
names as documents spell them, axes, features and what designers call the numbered ones, languages, a few measures of
the letters, and the 12 fonts whose letters look most like its own. It draws each font's letters and digits at one x-height and compares the drawings. A family's own
variants are left out, and so are fonts with the same letters under another name. The results go under `data/` in the
downloads bucket, with a manifest per release, and a later run reads only the families that changed. All of them take
about five minutes on four cores.

The drawings are kept in each cask's cache entry, for finding a font from a picture of it later.

### The download mirror

Downloads from hosts other than GitHub are kept as assets of the `font-sources` release, named by
SHA-256, so any lock builds the same files after its hosts go down or change them: gust.org.pl was down
for all of one build, and int10h.org once served Ac437 with a different hash. GitHub's downloads aren't
copied, since the mirror is no more durable than GitHub (`DURABLE_HOSTS` in `build-catalog.py`). Only
casks in the catalog are mirrored, since those are the ones with a license to redistribute; Apple's
fonts never are. After `build`, `scripts/build-catalog.py mirror` gathers what the mirror lacks into
`.cache/mirror/`, and `publish-fonts.sh upload` attaches it. Never delete the mirror's assets: an old
lock builds from them.

`lock` looks there too. When a host doesn't answer, a family Google also has would switch to Google's copy,
whose fonts can have other names, so a download the last lock used stays if the mirror has it.

## Apple's fonts

`Typecask/AppleFonts.json` and `Typecask/ApplePreviews/` list Apple's fonts and hold previews of the
downloadable ones. Regenerate them when a new iOS changes the list, with the **Apple fonts** workflow,
which opens a pull request, or locally:

```sh
xcrun simctl erase 'iPad Pro 11-inch (M5)'
TEST_RUNNER_TYPECASK_APPLE_FONTS_OUTPUT="$PWD/Typecask" xcodebuild test -project Typecask.xcodeproj \
    -scheme Typecask -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' \
    -only-testing:TypecaskUITests/ApplePreviewRenderer
./scripts/build-catalog.py apple-previews
```

`ApplePreviewRenderer` is a generator run as a test. It runs in the simulator because iOS's built-in
and downloadable fonts differ from the Mac's, and on an erased one so that fonts installed there don't
read as built in. It lists the fonts, downloads each downloadable family, and renders an image of it.

`apple-previews` then replaces each image with the family's preview face subset to its sample, from the
copy the simulator downloaded, so run it before erasing the simulator again. A family keeps its image
when the font's embedding permission is restricted (the least restrictive of its fsType bits counts, as
in Font Book), or when its sample needs shaping that only Apple's AAT tables provide, which fontTools
drops when it subsets. Apple's fonts themselves are never shipped.

Don't resolve a downloadable Apple font through Core Text on a Mac: even matching one that isn't
downloaded asks the user to download it. Reading the simulator's copies needs no Core Text.
