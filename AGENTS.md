# Typecask: notes for agents

Read [CONTRIBUTING.md](CONTRIBUTING.md) for building, checks, and commit message style, and
[docs/](docs) for how the app, font pipeline, articles, site, and releases work. These are the rules
that cost time to learn.

## Checks

```sh
swiftlint --strict
uvx ruff format --check scripts && uvx ruff check scripts
uvx --from shellcheck-py shellcheck scripts/*.sh
uvx --from shfmt-py shfmt -d scripts
uvx --from actionlint-py actionlint
scripts/build-catalog.py check-licenses
scripts/articles.py check
scripts/descriptions.py check
```

## Generated files

- Never hand-edit `Typecask/Catalog.json`, `Previews/`, `Licenses.deflate`, `AppleFonts.json`,
  `ApplePreviews/` or `Fonts.xcassets`, or the root `Licenses/`; change `scripts/build-catalog.py`
  and rebuild.
- `Typecask/Articles.json` comes from `articles/*.md` through `scripts/articles.py build`; the drafts in
  Claude Docs aren't the source. See [docs/articles.md](docs/articles.md).
- `Typecask/Languages.json` comes from `scripts/languages.py` (CLDR's exemplar characters, pinned); rerun it,
  don't edit it. Language data from hyperglot is GPL and can't ship.
- Look before deleting or overwriting anything generated: a full rebuild is hours of downloads.
- The boot volume is case-insensitive. For a case-only rename, write to a distinct temp name and
  `os.replace` it, never save-new-then-delete-old, and check the stored names after.
- `docs/icon/` and the About screen's `AboutIcon.imageset` are renders of `Typecask/AppIcon.icon`.
  Edit the icon in Icon Composer, then rerun `scripts/icon.sh`; see [docs/icon.md](docs/icon.md).

## Font pipeline

- Bump `PIPELINE_VERSION` when a change alters what a cask builds into, and `SKIP_VERSION` when it
  could rescue skipped casks; otherwise cached casks keep the old behavior.
- Builds must be byte-identical from the same lock on macOS and Linux: sort with explicit tie-breaks,
  don't iterate sets into output, open fonts with `recalcTimestamp=False`, use `hashlib` not `hash()`.
  Verify with two builds under different `PYTHONHASHSEED` values.
- Only `lock` touches the network to decide sources; `build` uses the lock's files (`.cache/downloads/`
  for `:no_check` casks), never re-resolving.
- Never delete assets of the `font-sources` release: it mirrors non-GitHub downloads by SHA-256, and old
  locks build from it. Mirror only casks in the catalog, which have a license.
- Shared packs are assigned by a hash of the token, so adding or removing a cask doesn't move others.
  Stay under 900 packs (Apple's cap is 1000).
- Every asset catalog group needs its own `Contents.json`, or `actool` silently ships an empty pack.
- Ship a cask only with a license. Never ship Apple's fonts; `apple-previews` subsets only what fsType
  permits (least restrictive bit wins).
- A rename of a cask's fonts strands the installed ones: the app knows them only by PostScript name. When an
  update changes a `primaryFont` or drops a name from `assets`, add the old names to `FormerFonts.swift`.
- Never ship a GPL or AGPL font: Apple's App Store terms conflict with GPL section 6, and a font
  exception doesn't cover it. Add it to `EXCLUDED`.
- Never ship a Fontshare font: ITF's Free Font License doesn't allow redistributing it through an app.
  `EXCLUDED_HOSTS` keeps out casks that download from fontshare.com. ITF's Google Fonts families are OFL.
- A license found through the GitHub API is the repository's, not the fonts': that's how Consolas
  got in under someone else's BSD license. Check a cask whose license came from there.
- Run font-heavy scripts under the cap, `python3 scripts/memcap.py 14 <command>`, and open fonts with
  `lazy=True`: fontTools has reached 26 GB and crashed the Mac, invisibly to RSS.
- On the Mac, never resolve a downloadable Apple font through Core Text; it pops a download dialog per
  font. `ApplePreviewRenderer` downloads them in the simulator.
- Keep `.cache/` on the boot disk.

## The site

- `site/` shows the version the App Store has, not main's: `scripts/site-catalog.sh` reads its `release-*`
  tag and writes `site/data/`, `site/static/p/`, `site/static/a/`, and `site/licenses/`, all gitignored.
  Run it before `hugo`. Anything new that needs a newer app checks the version (`_partials/released.html`).
- To show an unreleased version, build against its tag (`TYPECASK_RELEASE_TAG=testflight-N`) and upload it to
  a preview URL with `wrangler versions upload --preview-alias`, never `wrangler deploy`, which replaces
  typecask.app. See [docs/site.md](docs/site.md#previewing-an-unreleased-version).
- Previews hold about fifty glyphs, so nothing on the site can be set in a font but the sample line,
  except an article's specimen lines, each with a font of its own from `scripts/articles.py`.
- Safari can't draw COLRv1 and draws a COLRv1-only font as nothing, not its plain outlines. Anything set in
  a preview checks `_partials/colrv1.html` and puts `colrv1-note.html` beside it.
- `layouts/_markup/render-link.html` renders every Markdown link on the site, the catalog's descriptions
  too: it turns the articles' `font:`, `article:`, `collection:` and `term:` links into the site's.
- Apple's fonts stay off the site; `apple-previews` subsets Apple's own files.
- A `define` in a page template reaches a `block` in `baseof.html` only, never one inside a partial.
- Hugo's taxonomy map keys multi-word terms with spaces, so look a term page up with `site.GetPage`
  and a urlized path rather than `.Taxonomies.styles.Get`. That path misses names with accents, like
  Łukasz Dziedzic: find a designer's or foundry's page by title, through `_partials/maker-pages.html`.
- JSON numbers arrive as float64: `printf "%d"` needs an `int` cast first.
- The app screenshots in `site/assets/screens/VERSION/` come from `scripts/screenshots.sh`; retake them,
  don't edit them. The site shows the newest set the App Store's version has reached, so a new version's
  can merge before its release. `XCUIScreen` captures in portrait whichever way the device is held, so
  `SiteScreenshots` turns landscape shots upright itself.
- `apple-app-site-association` needs no version gate: iOS reads it only for an app whose entitlements
  claim typecask.app. Every path it claims must be one `DeepLink` or `SitePage` opens.

## SwiftUI

- A popover takes the frame of the view it's attached to. Attach it before `.position`, which fills its
  container, and anchor it to a view that's already where it should point: one moved into place as the
  popover opens keeps its old frame. `ArticleParagraph` points a term's popover at the term this way.
- A font's page is a plain `VStack`, with only the character grid drawing what's near the screen
  (`SpecimenCharacters`). In a `LazyVStack`, `scrollTo` landed by estimated heights of rows not yet
  built, negative padding left too few rows built, and ids repeated across groups mixed up their rows.
- `ScrollViewReader.scrollTo` finds a view only by an `.id` that's its outermost modifier.
- Don't write `@State` on every frame of a scroll: it rebuilt the page as it moved, and the scroll
  jumped back. `PageGeometry` is a plain class for that reason.
- `ScrollPosition.scrollTo(y:)` measures from under the navigation bar; `ScrollGeometry.contentOffset`
  doesn't.

## Signing and releases

- Verify in the simulator before publishing fonts or a release.
- Run `scripts/check-fonts.sh` before a release; App Store Connect rejects the build for any font
  that fails. CI runs it too, but skips with a warning while its macOS is older than 27.2 (see
  [docs/releasing.md](docs/releasing.md#check-the-fonts)). A symbol font's preview needs its 3.0 cmap kept.
- Never set a team in Xcode's Signing & Capabilities pane; it goes in the gitignored
  `Signing.local.xcconfig`.
- The App Store images are pages in `scripts/app-store/`. Change a page and rerun
  `scripts/screenshots.sh app-store-render`; never edit the PNGs.
- Releases sign manually: ad-hoc archive, then export with the stored certificate and profile.
  `-allowProvisioningUpdates` with an API key can't use cloud-managed distribution certificates.
- Check signing before the archive (`scripts/prepare-export.sh`), never after; xcodebuild reports
  signing errors only once it reaches signing.
- Export detail is in the `.xcdistributionlogs` bundle named on the export's first line, in the
  Darwin per-user temp directory (`TMPDIR` doesn't move it). Read the path from the log.
- Install the signed `.mobileprovision`, never the plist `security cms -D` decodes from it.
- A new entitlement, like Associated Domains, needs the capability on the App ID and a new profile in
  `APPLE_PROVISIONING_PROFILE`; `prepare-export.sh` fails early when the profile doesn't grant one.

## My Fonts

- Settings refuses a whole font profile if any payload holds more than one font as Core Text counts them:
  a collection goes in as separate files, and a variable font as its default style, its variation tables
  stripped (`SingleFonts`). Rebuild a font's checksums after changing its tables, or Settings installs the
  profile and no app can see the font.
- `ProfileServer` listens afresh for each offer: iOS takes back a suspended app's sockets and leaves a
  listener that reports ready but that Safari can't reach.

## Simulator and UI tests

- Erase the simulator before install tests: installed fonts outlive `simctl uninstall`.
- A cask is installed when it shows an Uninstall button, not the word "Installed" (the sidebar has
  an Installed collection).
- A cask whose primary face iOS already ships under the same PostScript name can't register (Core Text
  error 305) and shows "Built into iOS".
- A debug build carries only `Typecask/DebugFonts.xcassets`, from `scripts/debug-fonts.py`, and offers
  Install only for those casks; a release build carries only `Fonts.xcassets`, a 3 - 4 GB app
  (`EXCLUDED_SOURCE_FILE_NAMES`). `TYPECASK_ALL_FONTS` makes a debug app offer every cask, for screenshots.
- Screenshots lag taps by a second or two, input right after launch can be dropped, and rotation
  changes tap coordinates. Take a second screenshot before deciding a tap failed.
- In CI, wait for `simctl bootstatus -b` before the first test; a cold boot outlasts XCTest.
- On iPhone Duo's outer display a pushed page's back button isn't inside the navigation bar: find it as
  `app.buttons["BackButton"]`, not `app.navigationBars.buttons`.
- iPhone Duo: `idb hinge 180` unfolds it, but only from a fresh idb companion (`idb kill` first) after a
  test run, and folding it back leaves the outer display black until a reboot. Unfolded, `XCUIScreen.main`
  is still the outer display and synthesized drags don't reach the inner one.
- The iOS 27.2 simulator runtime (24B8117) lists the iPhone Duo as unsupported, so `simctl create` fails
  for it. `screenshots.sh app-store` then reuses the Duo's old shots until a runtime supports it again.
