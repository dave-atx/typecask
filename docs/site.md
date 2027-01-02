# The site

[typecask.app](https://typecask.app) is a Hugo site in `site/`, deployed to Cloudflare Workers as
static assets, with one small script that counts downloads. It describes the app, carries the privacy policy and support pages the App Store
listing points at, and publishes the whole font catalog, each family set in its own face and free to download.

## The catalog it shows

The site shows the version of the app the App Store has, not main's catalog, nor the newest TestFlight
build's. A fonts release merges into main most weeks and TestFlight builds go out whenever a
`testflight-N` tag is pushed, so either would offer fonts people can't install yet, and say what a
version people don't have yet does.

So each version submitted for review gets a `release-VERSION` tag on the commit its build came from,
`release-1.1` on the commit `testflight-16` built, say. `scripts/site-catalog.sh` asks Apple's lookup API
which version is live and builds from that version's tag; if the lookup fails or the version has no tag,
the site keeps the version it already serves, and the newest `release-*` tag, which may still be in review,
stands in only when that can't be read either. The site rebuilds every three hours, so a release reaches it the
same day, with nothing to flip by hand. The site serves `release.json` too, and when a deploy moves it to
another version the Site workflow posts the version's release notes in Discussions, under Announcements,
which GitHub tells everyone watching the repository about. From the tag it copies:

| Written to | From the tag |
| --- | --- |
| `site/data/catalog.json` | `Typecask/Catalog.json` |
| `site/static/p/` | `Typecask/Previews/`, each renamed by what's in it |
| `site/licenses/` | `Licenses/`, with any license kept by hand since (`scripts/licenses/casks/`) over it |
| `site/assets/icon.png` | `docs/icon/default.png`, the app icon as `scripts/icon.sh` renders it |
| `site/data/release.json` | the tag, version, build number (the `testflight-N` on the same commit), fonts release, commit and date |
| `site/data/notes.json` | release notes of every version up to the tag's, from main's `docs/release-notes/` so a line can be fixed after a release, for What's New |
| `site/data/webfonts.json` | Try It Out's manifest for the tag's fonts release, from R2 rather than the tag |
| `site/data/downloads.json` | the family downloads' manifest for the same fonts release, from R2 too |
| `site/data/articles.json`, `site/static/a/` | `Typecask/Articles.json` and `Typecask/ArticleFonts/`, the getting-started articles under `/start/` (see [articles.md](articles.md#on-the-site)), when the tag has them |

All of it is gitignored. The script runs `git archive` against the tag, so it works from a checkout
of any revision, and it fetches the tag itself when the clone doesn't have one, which is what CI
does. Set `TYPECASK_RELEASE_TAG` to build against a particular tag, as for a look at an unreleased
version.

`scripts/site-data.py` then readies the catalog and previews for the site. A preview's name in the app is the
same from one release to the next, so the site names each by a hash of its bytes and `static/_headers` has
browsers keep it for good, where they used to ask about every one on every page. A cask without a popularity
rank gets one past the end, since Hugo sorts a missing value first: 26 unranked fonts once led the catalog page
as #0. It also gives each cask what its page and the filters need:

- its license's name and what that allows in a line, from `scripts/license_policy.py`. One it has no line for shows
  its name alone.
- its tags, from google/fonts' scores of its families in `tags/all/families.csv`, as of the commit the version's
  lock pins. `TAGS` in the script sets each tag's cutoff. A Nerd Font takes its original's.
- the line its share card is drawn with.

`data/filters.json` lists the filters, and the words people type for them.

Try It Out on a font page reads `site/data/webfonts.json`, the manifest `scripts/web-fonts.py` put on R2
for the fonts release the tag pins (`fontsTag` in `release.json`), and loads the font's WOFF2 faces
from `webFontsURL`, fonts.typecask.app, only once someone presses the button (`assets/js/try.js`). A
release with no manifest yet leaves the section out. The bucket's CORS rule lets typecask.app, and the
preview URLs (below), load them.

More like this on a font's page, and much of the public data, come from `site/data/fontdata.json`, what
`scripts/font-data.py` found in the same release's families (see [font-pipeline.md](font-pipeline.md#font-data)).
Without it, More like this shows fonts of the same style and about as popular, and the measured filters and OpenType
switches aren't there.

## Public data

`/data/v1/fonts.json` and a file per font in `/data/v1/fonts/` are the catalog for other people's tools, made by
`_partials/public-data.html`. [/data/](https://typecask.app/data/) documents them, and puts them under CC0. `v1` can gain
fields and never loses or renames one. Descriptions stay out, since most are the makers' own words.

## Getting a font

The Get button beside a font's name (`_partials/get.html`) opens a panel with every way to get it, in two parts. On a
computer: its makers' download, ours of the whole family, and `brew install --cask`. On an iPhone or iPad: the app, and a
QR code that opens the page on a phone. The downloads say they won't install on a phone. A small inline script
(`assets/js/order.js`) puts the part for the visitor's device first and leaves out steps for other computers, before the
page is drawn. An iPad says it's a Mac, so a Mac with a touchscreen counts as an iPad. Without JavaScript, all of
it shows. The site can't know what a visitor has installed, and doesn't guess.

The download is what `scripts/family-zips.py` made for the fonts release the tag pins, from `downloadsURL`,
downloads.typecask.app (see [font-pipeline.md](font-pipeline.md#family-downloads)): a zip, or the font file itself
for a family that's one. A cask with none, because it's too large or a file in it names another license, gets its
makers' instead: a Google family's Google Fonts page, from `googleFamily`, else the cask's own archive or font
file, from `download`. `build-catalog.py` sets that only for a zip, a tarball, or a font file, not an installer, a
disk image, or a 7-Zip archive. Anything else gets the font's home page.

Google Fonts or the makers' own download comes first, then ours. A font whose makers have only a home page has ours first.

The command shows unless the catalog marks the cask `homebrew: false` (the `EXTRA_CASKS` Homebrew doesn't have).
A font whose Nerd Font (`nerdFont`) is in Homebrew offers that one's command too.

Styles, below it, sets each style in itself from the web fonts, every named style of a variable font included, with
sliders for its axes. Try It Out has a switch for each OpenType feature in the font data that a browser leaves off
(`assets/js/lib/features.js`), named as the app names them, with the designer's own names for the stylistic sets. The
faces load as they come near, and a font over 5 MB waits for a press.

A page under the plain OFL links [/licenses/ofl/](https://typecask.app/licenses/ofl/) and carries its own copyright
lines, rather than the same license 2,000 times over. Its own copy is at `/licenses/text/SLUG.txt`.

### The shortlist

A heart on any font adds it to the visitor's shortlist, a list of slugs in `localStorage` that never leaves the
browser. `/shortlist/` sets the fonts in the visitor's own text and gets them all at once: one zip, one Homebrew
command, or a Brewfile. The zip is made in the browser (`assets/js/lib/zip.js`) by copying the already compressed
files out of each family's zip, so nothing's unpacked. The page keeps the list in its address after the #, for a
bookmark or a link. Someone else's list opens as a Shared shortlist, which is the app's name for one too, with a box to
save it from, and leaves My shortlist alone until then. The app has a shortlist of its own, and from 1.3 opens such a
link itself.

Its Compare view sets up to four of them side by side in the visitor's own text, at one size, weight, and line height,
or lays each over the first with their baselines together. `assets/js/lib/compare.js` reads the faces and measurements
from `js/compare.HASH.json`, about 130 KB compressed, once the view is opened, and a font without the weight asked for
shows its nearest. To find the characters a font lacks, it measures each with `lib/blank-font.js` as the fallback: a
font from `scripts/blank-font.py` whose every character is eight ems wide.

### Free alternatives and missing fonts

`/alternatives/` and `/missing-fonts/` have [a page of their own](missing-fonts.md).

### New fonts, feeds, and the glossary

`/new/` lists the fonts added since the catalog came out, by day, then those their makers have updated since.
`/new/feed.xml` has an entry for each of those days, and `/start/feed.xml` one for each guide, dated by
`site/data/guides.toml`: a new guide needs its day there, and `scripts/articles.py check` says so. `/glossary/` is
`articles/glossary.md` with links to the guides and styles that go with each term. A guide's Shortlist all adds every
font it shows.

### Works in

`/works-in/` has the apps that show installed fonts, each once it's been [tested on a device](works-in.md).

### The header

The header has Fonts, Guides, and the shortlist. Every page about fonts has a row of tabs under it: Browse, New, Free
alternatives, Missing fonts, and Works in once it has a page. A new way to find a font goes there, in `header.html`'s
`$tabs`, and everything else in the footer.

### The home page

The home page leads with links to missing fonts, free alternatives, and the guides
(`_partials/home-tasks.html`), then fonts climbing this month, then four Start Here guides picked by hand in `site/data/home.toml`,
each as a cover with its title set in a font from the guide (`_partials/guide-covers.html`). The app comes next, with the
newest version's headline feature in a paragraph under its specimen.

### The finer styles

`/styles/geometric/` and the rest list the fonts in each of the app's finer styles, and a design style's page links
the ones under it. They're terms of the `styles` taxonomy, from the catalog's `finerStyles`, so they appear with the
first App Store version whose catalog has it, 1.3, and need no version check. `_partials/finer-styles.html` has their
names, order, and words, which match `Typecask/FinerStyle.swift`. Hugo makes the address from the name, as
`FinerStyle.siteSlug` spells it.

Its fonts' names, previews and downloads come from one file, `js/fonts.HASH.json`, about 230 KB compressed, that no
other page loads.

### Counting

The site counts three things by font: downloads, copied commands, and QR codes shown. `assets/js/lib/count.js` sends
each press to `/count`, and `worker/index.js` writes the cask and the event to a Workers Analytics Engine
dataset, `typecask_presses`, and nothing about the visitor. It counts presses rather than files served, so a crawler
or a resumed download doesn't count. Analytics Engine keeps three months. To read four weeks of it:

```sh
cf analytics-engine sql query --body "SELECT blob1 AS event, index1 AS font, SUM(_sample_interval) AS presses
  FROM typecask_presses WHERE timestamp > NOW() - INTERVAL '28' DAY
  GROUP BY event, font ORDER BY presses DESC LIMIT 50"
```

## What waits for a version

What depends on the version follows the App Store's too. What's New (`content/_content.gotmpl`) exists only once the
live version has notes. `_partials/released.html` says whether the live version is at least a given one. Templates and styles still deploy as soon as they're
pushed, so anything new that needs a newer app has to check the version that way.

## Building it

```sh
scripts/site-catalog.sh          # from the repository root
cd site && hugo server
```

Hugo 0.170 or later. `hugo server` leaves out the share cards, which take a minute or two to draw the first time;
`hugo` draws them and keeps them in `resources/_gen`, and then a full build is about ten seconds for some 3,000 pages: one per cask, design style,
foundry, and designer, the catalog, the home page, and the documents.

Pages come from `content/fonts/_content.gotmpl`, a content adapter that emits one page per cask
straight out of `catalog.json`. There are no per-font Markdown files to maintain; a fonts release
changes the catalog and the pages follow.

Designers and foundries are taxonomies too, from each cask's `designers` and `foundries`, with an index
of each at `/designers/` and `/foundries/`, A to Z or, through `assets/js/makers.js`, most fonts first
(`?sort=fonts`). A catalog from before `scripts/makers.json` lists Google's credits,
people and foundries together, under `designers`, so the content adapter makes no maker pages for a catalog
without `foundries` and lists the names on each font's page as before. Hugo would capitalize term titles
(dtinth as "Dtinth"), so `capitalizeListTitles` is off and each taxonomy's index takes its title from
`content/<taxonomy>/_index.md`. Templates find a maker's page by title through `_partials/maker-pages.html`:
`site.GetPage` with a urlized path misses names like Łukasz Dziedzic. A content adapter in each of
`content/designers/` and `content/foundries/` (`_partials/maker-term-pages.html`) sets every maker's page
at the slug the articles link it by, `_partials/maker-slug.html`, rather than Hugo's, which keeps the dot in
andrey-v.-panov and the + in M+: the app's Share sends a maker's page by that slug.

## How the specimens work

Every specimen on the site is the preview file the app ships: the cask's primary face subset to the
gallery's sample text, renamed `TypecaskPreview-<cask>`, roughly fifty glyphs. That's the whole
Latin lowercase, the digits, a capital T and the sample's punctuation, which is enough for the
sample line and nothing else. A font's own name can't be set in its own face, and neither can
anything a visitor might type. Where someone can type, on the home page and the shortlist, each font's web font
loads whole once they do (`assets/js/lib/typed.js`), so the home page picks small ones.

The catalog page carries a row for every cask, over 2,100. The first 24 get a `@font-face` rule in the
page's head; the rest load as they come near the viewport, in `assets/js/catalog.js`, so a visit
downloads the dozen faces it actually shows instead of 40 MB. Rows use `content-visibility: auto` so the
browser doesn't lay out what nobody has scrolled to. Search, filtering and sorting are over the DOM,
with the state in the query string. Words in a search are alternatives, so `rubik gidole` lists both,
and search reads descriptions too, from `fonts/search.*.json`: each description's distinct words, about
1.3 MB (280 KB compressed), which the page fetches the first time someone searches rather than carrying
it. Names that match come before descriptions that do.

A style's, foundry's, or designer's page has the same sorts as the catalog (`_partials/page-wall.html`), once it has
three fonts. `assets/js/lib/order.js` has the orders for both. Recently added is `?sort=newest`, its first name.

The filters combine: one design style, one writing system, and any number of tags and collections, each showing how
many fonts it would leave and off when that's none. Weight, width, lowercase height, and contrast come in bands, and two
bands of one measure show the fonts in either. `scripts/site-data.py` sorts each font into them (`BANDS`) from what
`scripts/font-data.py` measured of its regular style, the one the page shows, so a family isn't found by its black.
Handwriting has no weight or contrast, since a pen's strokes cross where they're measured, and nor do fonts drawn as
outlines or distressed. A search for words that name filters, like "rounded", offers
them. The address keeps them all (`?style=serif&tag=vintage&sort=newest`), and a filtered page's canonical URL is
still `/fonts/`. Without JavaScript the whole catalog is still
there in the system face, and every font still has its own page.

Ten fonts' only color is COLRv1, like Honk and Foldit, which Safari can't draw: it draws them as nothing,
not as their plain outlines. `scripts/color-fonts.py` finds them among the previews, from each file's table
directory, and `site-catalog.sh` writes the list to `data/colrv1.json`. Everything set in a preview checks
it (`_partials/colrv1.html`) and puts a note beside the text (`_partials/colrv1-note.html`), and `site.css`
shows the note in its place, and hides Try It Out, only under `@supports not font-tech(color-COLRv1)`. Chrome
and Firefox draw the fonts and never see a note. The app draws them through Core Text, in color.

Apple's fonts aren't on the site. The app lists them, but `apple-previews` subsets Apple's own font
files, and publishing those on a website is a different kind of distribution from shipping them
inside an iOS app.

## Share cards

A link to a font's page shows a 1200 × 630 picture of it: its name over a line set in the font.
`_partials/share-card.html` draws it from the preview with Hugo's `images.Text`, and the name in Inter, a bold cut of
which is in `assets/og/` with its license. Hugo sets one character after another, without shaping, and can't read a
variable CFF font or draw color, so `site-data.py` gives those no `cardLine`, nor a font whose only line is in a
script like Arabic or Devanagari, and their cards are the name alone. About 40 are.

## Screenshots

The home page's pictures of the app are real screenshots, in `site/assets/screens/VERSION/`, and Hugo
serves them as WebP at 1x and 2x through `layouts/_partials/screenshot.html`. They're checked in, since
the site builds on Linux, where there's no simulator. There's a set per app version, and the site shows
the newest the App Store's version has reached, like anything else gated on the version, so new
screenshots can merge before their release; a preview built against a `testflight-N` tag shows its
version's. Delete a set once the App Store is past it. To retake them for the project's
`MARKETING_VERSION`:

```sh
scripts/screenshots.sh
```

It runs `TypecaskUITests/SiteScreenshots` on an iPhone 18 Pro and an iPad Pro 13-inch (M5) at once,
in dark appearance with the status bar at 9:41, from a copy of the project whose debug fonts are the
detail page's cask's alone, so its full specimen loads, and takes about five minutes. Each test drives the app to one screen and attaches
it under the name the page uses:

- `iphone-samples`: All Fonts by Trending, as sample lines, scrolled to start at the first
  handwriting font. The top of Trending is mostly monospaced fonts, which look alike; the test reads
  the catalog to find that font, so the shot keeps up as Trending changes.
- `iphone-detail`: Caveat's page. A handwriting font, the style least like the rest.
- `iphone-specimen`: DINish's character grid, from its full specimen.
- `iphone-article`: the Inspired by the classics guide in Start Here.
- `ipad-gallery`: All Fonts by Trending, in landscape.
- `ipad-specimen`: DINish's page in landscape at its styles, with On This Page beside it.

The build carries the fonts of the two casks whose pages it shows, so their full specimens load.

To add one, add a test that snaps a new name, then use that name in the page.
`TYPECASK_SCREENSHOT_PHONE` and `TYPECASK_SCREENSHOT_PAD` pick other simulators,
`TEST_RUNNER_TYPECASK_SCREENSHOT_CASK` another cask for the detail page, and
`TEST_RUNNER_TYPECASK_SCREENSHOT_SPECIMEN` another for the specimen shots. A failing test leaves the
screenshots as they were, prints why, and keeps `Screenshots.xcresult` (gitignored), with a screen
recording and the UI hierarchy at the failure.

Nothing needs installing beyond Xcode: `simctl` sets the appearance and status bar and `xcresulttool`
exports the attachments. `oxipng` shrinks the PNGs, as it does the previews.

## Deploying

`.github/workflows/site.yml` builds and deploys. It runs every three hours, which is how a new App Store
version and rating reach the site. It also runs on a push to main that touches `site/`, on pull requests
that touch it (build only, no deploy), when a **TestFlight** run succeeds, and from the Actions tab.

Cloudflare Workers Builds would have been less machinery, but it only triggers on branch pushes and this
has to run on a schedule. If a branch push ever becomes enough, the build moves there with little
change: `HUGO_VERSION` is the same variable Workers Builds reads.

It needs these in the repository's Actions settings:

| Name | What it is |
| --- | --- |
| `CLOUDFLARE_API_TOKEN` | a token with Workers Scripts:Edit on the account |
| `CLOUDFLARE_ACCOUNT_ID` | the account the Worker lives in |

`site/cloudflare.config.ts` names the Worker, its script and its bindings, and `cf deploy` builds and uploads it all,
with the Cloudflare CLI ([`cf`](https://developers.cloudflare.com/cf/)) that `site/package.json` pins. cf builds with
Vite (`vite.config.js`), which bundles `worker/index.js` and takes `public/` as Hugo built it, so run `hugo` first.
The script runs for `/count` and for paths that aren't files, which get Hugo's `404.html` with a 404.
`cf deploy --dry-run` checks the config and the files without uploading.

The build is about 9,400 files and 260 MB, against Cloudflare's limits of 20,000 files per version on the
free plan and 25 MiB per file. The catalog page is 1.2 MB, about 150 KB over the wire.

### Previewing an unreleased version

Cloudflare's preview URLs show a version of the site without deploying it. Build against the version's
`testflight-N` tag with the preview's address as the base URL, and upload it under an alias:

```sh
TYPECASK_RELEASE_TAG=testflight-21 scripts/site-catalog.sh
cd site && hugo --gc --minify --baseURL https://v1-2-typecask-site.marquard-org.workers.dev/
npm ci
npx cf workers versions create --preview-alias v1-2
```

It serves at `https://ALIAS-typecask-site.marquard-org.workers.dev`, with `X-Robots-Tag: noindex`, and
typecask.app keeps the App Store's version: an upload makes a version without deploying it. Uploading again
with the same alias moves it to the new version. Never preview with `cf deploy`, which replaces
typecask.app.

- `previewUrls: true` in `site/cloudflare.config.ts` keeps preview URLs on through CI's deploys, and
  `workersDev: false` keeps the Worker's plain workers.dev address off.
- It runs locally, after `npx cf auth login`. The Site workflow only deploys.
- The fonts bucket's CORS rule allows `https://*.marquard-org.workers.dev`, so Try It Out works there too.
- `site-catalog.sh` takes the articles from the tag. To preview article edits a tag doesn't have yet, copy
  `Typecask/Articles.json` over `site/data/articles.json` before `hugo`; a changed specimen line also needs
  `scripts/articles.py web site/static/a` after copying `Typecask/ArticleFonts/` there.

## Things that are set, and where

`site/hugo.toml` holds the lot:

- `appStoreID` is 6826936046 and `appStoreLive` is true, so the download buttons are Apple's
  "Download on the App Store" badge (`assets/img/app-store-badge.svg`, from Apple's marketing tools,
  unaltered) and Safari shows its Smart App Banner. With it false they point at `testflightURL`, or
  read "Coming to the App Store" when that's empty, and never render a link to a listing that isn't
  public.
- `appStoreProviderToken` is the account's provider token, the `pt` in a campaign link that App Store Connect
  makes (App Analytics, Acquisition, Campaigns). With it, every App Store link and the Smart App Banner carry a
  campaign for the kind of page they're on (`_partials/campaign.html`): `font-page`, `wall`, `guide`, or
  `site` for the rest. App Analytics shows a campaign once five people have installed from it. Empty, as it is
  until someone fills it in, leaves the links plain.
- The Smart App Banner is the site's only way into the app. It hands the app the page's own URL as
  `app-argument`, which 1.1 and later open. Pages had an Open in Typecask button too, a `typecask://` link, but
  Safari shows an error for one when the app isn't installed, and a page can't tell. The shortlist's page writes its
  list into the tag as it loads, since the list is only in the browser.
- `_partials/app-store.html` reads the app's US rating from Apple's lookup API
  (`itunes.apple.com/lookup`) at build time, which the three-hourly rebuild keeps current. The home page
  shows it under the badge once there is one, and a failed lookup only drops it, with a warning.
- `_partials/structured-data.html` writes JSON-LD for Google: `WebSite` and `MobileApplication`,
  with the rating as `aggregateRating`, on the home page, and `BreadcrumbList` on font and style
  pages. Google shows the app as a rich result only with a rating, and wants the rating visible on
  the page, which is why the home page shows it.
- `_partials/app-site-association.html` writes `/.well-known/apple-app-site-association`, which opens
  the pages the app has in it as universal links (see [how it works](how-it-works.md#links)), with the team
  from `HUGO_PARAMS_APPLETEAMID`, which `site.yml` sets from the `APPLE_TEAM_ID` variable. A build without
  it, like a local one, writes no file. It needs no version gate for what 1.2 opens: iOS reads it only for an app
  that claims typecask.app in its entitlements, which 1.1 doesn't. A path a later version learns to open is gated
  on that version, as `/shortlist/` with a list after its # is on 1.3. `static/_headers` serves it as JSON. It leaves out All
  Fonts with a query, like `/fonts/?style=serif`, which the app would open without the filter. Within the
  site, the Smart App Banner does the same job, with the page's URL as `app-argument`.
- Cloudflare Web Analytics is turned on in Cloudflare's dashboard, which adds its script to typecask.app's
  pages as it serves them. It's cookieless, and it's what `/privacy/` describes. `cloudflareAnalyticsToken`
  stays empty: setting it would have production builds load the script a second time.
- `supportEmail` is empty, so `/support/` points at GitHub Issues only.

The site is dark only, from the app icon: near-black, cream, one orange. The chrome is set in the
system face, so the specimens are the only typography on the page and a site whose selling point is
that nothing is collected makes no third-party font request.
