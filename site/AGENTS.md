# The site: notes for agents

[docs/site.md](../docs/site.md) covers how the site is built, deployed, and previewed.

- `site/` shows the version the App Store has, not main's: `scripts/site-catalog.sh` reads its `release-*`
  tag and writes `site/data/`, `site/static/p/`, `site/static/a/`, `site/static/licenses/`, and `site/licenses/`,
  all gitignored.
  Run it before `hugo`. Anything new that needs a newer app checks the version (`_partials/released.html`).
- Previews hold about fifty glyphs, so nothing on the site can be set in a font but the sample line,
  except an article's specimen lines, each with a font of its own from `scripts/articles.py`.
- `scripts/site-data.py` renames the previews by hash and gives unranked casks a popularity of 99999: show a rank
  through `_partials/rank.html`, never on its own.
- `hugo --quiet` hides errors and leaves the last build in place. Leave it off.
- Go's templates take an attribute named `data-style` for CSS and rename it when the name comes from a variable, so a
  row's design style is `data-kind`.
- A script in `assets/js/` loads through `_partials/script.html`, which bundles what it imports from
  `assets/js/lib/`. Nothing about a visitor goes to `/count`: only the cask and which button.
- The site can't tell what a visitor has installed, and mustn't claim to. `assets/js/lib/device.js` says only which
  kind of device it is.
- Never link to `typecask://`: Safari shows an error without the app. The Smart App Banner opens the page in it.
- Every App Store link goes through `_partials/download-button.html`, which adds the page's campaign.
- Safari can't draw COLRv1 and draws a COLRv1-only font as nothing, not its plain outlines. Anything set in
  a preview checks `_partials/colrv1.html` and puts `colrv1-note.html` beside it.
- `layouts/_markup/render-link.html` renders every Markdown link on the site, the catalog's descriptions
  too: it turns the articles' `font:`, `article:`, `collection:` and `term:` links into the site's.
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
