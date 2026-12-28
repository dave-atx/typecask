# The site

[typecask.app](https://typecask.app) is a Hugo site in `site/`, deployed to Cloudflare Workers as
static assets. It describes the app, carries the privacy policy and support pages the App Store
listing points at, and publishes the whole font catalog, each family set in its own face.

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
| `site/licenses/` | `Licenses/` |
| `site/assets/icon.png` | `docs/icon/default.png`, the app icon as `scripts/icon.sh` renders it |
| `site/data/release.json` | the tag, version, build number (the `testflight-N` on the same commit), fonts release, commit and date |
| `site/data/notes.json` | release notes of every version up to the tag's, from main's `docs/release-notes/` so a line can be fixed after a release, for What's New |
| `site/data/webfonts.json` | Try It Out's manifest for the tag's fonts release, from R2 rather than the tag |
| `site/data/articles.json`, `site/static/a/` | `Typecask/Articles.json` and `Typecask/ArticleFonts/`, the getting-started articles under `/start/` (see [articles.md](articles.md#on-the-site)), when the tag has them |

All of it is gitignored. The script runs `git archive` against the tag, so it works from a checkout
of any revision, and it fetches the tag itself when the clone doesn't have one, which is what CI
does. Set `TYPECASK_RELEASE_TAG` to build against a particular tag, as for a look at an unreleased
version.

`scripts/site-data.py` then readies the catalog and previews for the site. A preview's name in the app is the
same from one release to the next, so the site names each by a hash of its bytes and `static/_headers` has
browsers keep it for good, where they used to ask about every one on every page. A cask without a popularity
rank gets one past the end, since Hugo sorts a missing value first: 26 unranked fonts once led the catalog page
as #0.

Try It Out on a font page reads `site/data/webfonts.json`, the manifest `scripts/web-fonts.py` put on R2
for the fonts release the tag pins (`fontsTag` in `release.json`), and loads the font's WOFF2 faces
from `webFontsURL`, fonts.typecask.app, only once someone presses the button (`assets/js/try.js`). A
release with no manifest yet leaves the section out. The bucket's CORS rule lets typecask.app, and the
preview URLs (below), load them.

A font page's On your computer section gives the cask's `brew install --cask` command, which Homebrew runs
on Linux too since 4.5, unless the catalog marks the cask `homebrew: false` (the `EXTRA_CASKS` Homebrew
doesn't have). Then, without Homebrew, where to download it, and how to install the files on a Mac, on
Windows, and on Linux. The download is a Google family's Google Fonts page, from `googleFamily`, else the
cask's own archive or font file, from `download`: `build-catalog.py` sets it only for a zip, a tarball, or a
font file, not an installer, a disk image, or a 7-Zip archive. Anything else gets the font's home page. A
catalog from before those fields offers the command for every cask, knows a Google family only by its
homepage, and has no downloads.

What depends on the version follows it too. What's New (`content/_content.gotmpl`) exists only once the
live version has notes. `_partials/released.html` says whether the live version is at least a given one. Templates and styles still deploy as soon as they're
pushed, so anything new that needs a newer app has to check the version that way.

## Building it

```sh
scripts/site-catalog.sh          # from the repository root
cd site && hugo server
```

Hugo 0.170 or later. A full build is about three seconds for some 3,000 pages: one per cask, design style,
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
anything a visitor might type. Serving wider subsets would mean a new `build-catalog.py`
subcommand and something like 60 - 120 MB of woff2.

The catalog page carries a row for every cask, over 2,100. The first 24 get a `@font-face` rule in the
page's head; the rest load as they come near the viewport, in `assets/js/catalog.js`, so a visit
downloads the dozen faces it actually shows instead of 40 MB. Rows use `content-visibility: auto` so the
browser doesn't lay out what nobody has scrolled to. Search, filtering and sorting are over the DOM,
with the state in the query string. Words in a search are alternatives, so `rubik gidole` lists both,
and search reads descriptions too, from `fonts/search.*.json`: each description's distinct words, about
1.3 MB (280 KB compressed), which the page fetches the first time someone searches rather than carrying
it. Names that match come before descriptions that do. Without JavaScript the whole catalog is still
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

`site/cloudflare.config.ts` names the Worker, and `cf deploy ./public` uploads what Hugo built, with the
Cloudflare CLI ([`cf`](https://developers.cloudflare.com/cf/)) that `site/package.json` pins. There's no Worker
script: unmatched paths get Hugo's `404.html` with a 404. Pass the directory: without it, `cf` looks for a
project to build. `cf deploy ./public --dry-run` checks the config and the files without uploading.

The build is about 5,200 files and 84 MB, against Cloudflare's limits of 20,000 files per version on the
free plan and 25 MiB per file. The catalog page is 1.1 MB, about 120 KB over the wire.

### Previewing an unreleased version

Cloudflare's preview URLs show a version of the site without deploying it. Build against the version's
`testflight-N` tag with the preview's address as the base URL, and upload it under an alias:

```sh
TYPECASK_RELEASE_TAG=testflight-21 scripts/site-catalog.sh
cd site && hugo --gc --minify --baseURL https://v1-2-typecask-site.marquard-org.workers.dev/
npm ci
npx cf workers versions create ./public --preview-alias v1-2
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
  Safari shows an error for one when the app isn't installed, and a page can't tell.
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
  it, like a local one, writes no file. It needs no version gate: iOS reads it only for an app that claims
  typecask.app in its entitlements, which 1.1 doesn't. `static/_headers` serves it as JSON. It leaves out All
  Fonts with a query, like `/fonts/?style=serif`, which the app would open without the filter. Within the
  site, the Smart App Banner does the same job, with the page's URL as `app-argument`.
- Cloudflare Web Analytics is turned on in Cloudflare's dashboard, which adds its script to typecask.app's
  pages as it serves them. It's cookieless, and it's what `/privacy/` describes. `cloudflareAnalyticsToken`
  stays empty: setting it would have production builds load the script a second time.
- `supportEmail` is empty, so `/support/` points at GitHub Issues only.

The site is dark only, from the app icon: near-black, cream, one orange. The chrome is set in the
system face, so the specimens are the only typography on the page and a site whose selling point is
that nothing is collected makes no third-party font request.
