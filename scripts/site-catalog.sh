#!/bin/sh
# Copies the catalog, previews and licenses that the shipping app carries into site/, where Hugo
# reads them, with that version's release notes.
#
# The site has to describe the app people can install, not main, nor the newest TestFlight build. A
# fonts release merges into main most weeks and TestFlight builds go out whenever a testflight-N tag
# is pushed, but the App Store serves the version Apple last released. So each version submitted for
# review gets a release-VERSION tag on the commit its build came from, and this asks Apple's lookup API
# which version is live and builds from that version's tag: new fonts, What's New and anything gated on
# the version go live with the release, on the next site build after it. If the lookup fails, or the
# live version has no tag, the site keeps the version it already serves. The newest release-* tag, which may
# still be in review, stands in only when the site's version can't be read either.
#
# Everything this writes is gitignored. Run it before hugo, locally and in CI. TYPECASK_RELEASE_TAG
# builds from a particular tag, as for a look at an unreleased version.
set -eu

cd "$(dirname "$0")/.."

APP_ID=6826936046
pattern=${TYPECASK_RELEASE_TAGS:-release-*}
tag=${TYPECASK_RELEASE_TAG:-}

# Has the tag, fetching just its commit when the clone hasn't: a shallow CI clone carries no tags, and
# the whole history is a fonts release of previews every week, none of which is needed.
have_tag() {
    if git rev-parse --verify --quiet "$1^{commit}" > /dev/null; then
        return 0
    fi
    if git ls-remote --exit-code --tags --refs origin "$1" > /dev/null 2>&1; then
        echo "site-catalog.sh: fetching $1"
        git fetch -q --depth 1 origin "refs/tags/$1:refs/tags/$1"
        return 0
    fi
    return 1
}

if [ -z "$tag" ] && [ "$pattern" = "release-*" ]; then
    live=$(curl -fsS --max-time 20 "https://itunes.apple.com/lookup?id=$APP_ID&country=us" 2> /dev/null |
        python3 -c 'import json, sys; print(json.load(sys.stdin)["results"][0]["version"])' 2> /dev/null || true)
    # The lookup can answer from a stale cache for hours after a release: on 18 November 2026 it said
    # 1.0 again seven hours after saying 1.1, and the site went back to 1.0. The App Store never goes
    # back a version, so neither does the site: an older answer than the version it serves gives way.
    served=$(curl -fsS --max-time 20 https://typecask.app/release.json 2> /dev/null |
        python3 -c 'import json, sys; print(json.load(sys.stdin)["version"])' 2> /dev/null || true)
    if [ -n "$live" ] && [ -n "$served" ] && [ "$live" != "$served" ] &&
        [ "$(printf '%s\n%s\n' "$live" "$served" | sort -V | tail -1)" = "$served" ] &&
        have_tag "release-$served"; then
        echo "site-catalog.sh: the App Store's lookup says $live, older than the site's $served; keeping $served" >&2
        live=$served
    fi
    if [ -n "$live" ] && have_tag "release-$live"; then
        tag="release-$live"
        echo "site-catalog.sh: the App Store has $live"
    elif [ -n "$served" ] && have_tag "release-$served"; then
        tag="release-$served"
        echo "site-catalog.sh: no tag for the App Store's version (${live:-lookup failed}); keeping the site's $served" >&2
    else
        echo "site-catalog.sh: no tag for the App Store's version (${live:-lookup failed}); using the newest" >&2
    fi
fi

if [ -z "$tag" ]; then
    # Version sort, so release-1.10 comes after release-1.9 rather than before it.
    tag=$(git tag --list "$pattern" --sort=v:refname | tail -1)
fi

if [ -z "$tag" ]; then
    tag=$(git ls-remote --tags --refs origin "$pattern" | sed 's|.*refs/tags/||' | sort -V | tail -1)
    if [ -n "$tag" ]; then
        have_tag "$tag"
    fi
fi

if [ -z "$tag" ]; then
    echo "site-catalog.sh: no tag matches '$pattern', here or on the remote." >&2
    exit 1
fi

if ! have_tag "$tag"; then
    echo "site-catalog.sh: tag '$tag' isn't here or on the remote." >&2
    exit 1
fi

echo "site-catalog.sh: building the site from $tag"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

# git archive reads the tag's tree, so this works on a checkout of any other revision. Licenses come
# from the same tag as the fonts they cover; the app and the site both have to ship a font's license
# with the font. The icon is scripts/icon.sh's render of AppIcon.icon; tags from before AppIcon.icon
# have only the flat PNG of the old icon set.
icon=docs/icon/default.png
if ! git cat-file -e "$tag:$icon" 2> /dev/null; then
    icon=Typecask/Assets.xcassets/AppIcon.appiconset/icon-1024.png
fi
git archive "$tag" Typecask/Catalog.json Typecask/Previews Licenses "$icon" | tar -x -C "$tmp"

rm -rf site/data/catalog.json site/data/release.json site/data/notes.json site/data/webfonts.json \
    site/data/articles.json site/data/colrv1.json site/data/filters.json site/data/downloads.json \
    site/data/fontdata.json \
    site/static/release.json site/static/p site/static/a site/static/licenses site/licenses \
    site/assets/icon.png
mkdir -p site/data site/static site/licenses site/assets

mv "$tmp/Typecask/Catalog.json" site/data/catalog.json
mv "$tmp/Typecask/Previews" site/static/p
mv "$tmp/Licenses"/*.txt site/licenses/
# A license kept by hand since the release is the right one for a font that went out with only part of it, or
# with another's.
for kept in scripts/licenses/casks/*.txt; do
    if [ -f "site/licenses/${kept##*/}" ]; then
        cp "$kept" site/licenses/
    fi
done
# For /licenses/ofl/, which every font under the plain OFL links.
cp scripts/licenses/OFL.txt site/licenses/OFL.txt
# The fonts release the version has, which its web fonts, downloads and font data are filed under.
fonts_tag=$(git show "$tag:Typecask/FontsAsset.json" 2> /dev/null | python3 -c 'import json, sys; print(json.load(sys.stdin)["tag"])' 2> /dev/null || true)

# What's in each family, and the fonts that look most like it: what scripts/font-data.py published for the same
# release. Without it, More like this falls back on popularity, the catalog page has no measured filters, comparing
# fonts has no measurements, and the public data leaves out what only it knows.
if [ -n "$fonts_tag" ] && curl -fsS --max-time 60 -o site/data/fontdata.json \
    "https://downloads.typecask.app/data/manifests/v1/$fonts_tag.json" 2> /dev/null; then
    echo "site-catalog.sh: font data from $fonts_tag"
else
    echo '{}' > site/data/fontdata.json
    echo "site-catalog.sh: no font data for ${fonts_tag:-this tag}; fonts are related by popularity" >&2
fi

# google/fonts' tag scores, for the catalog page's filters, as of the commit the version's fonts come from.
google=$(git show "$tag:fonts.lock.json" | python3 -c 'import json, sys; print(json.load(sys.stdin)["googleFonts"])')
if curl -fsS --retry 3 --max-time 60 -o "$tmp/families.csv" \
    "https://raw.githubusercontent.com/google/fonts/$google/tags/all/families.csv"; then
    set -- --tags "$tmp/families.csv"
else
    echo "site-catalog.sh: can't read google/fonts' tags; the catalog page goes without them" >&2
    set --
fi
python3 scripts/site-data.py --measures site/data/fontdata.json "$@"
# The previews whose only color is COLRv1, which Safari draws blank: the site says so in their place
# there (_partials/colrv1.html).
python3 scripts/color-fonts.py site/static/p > site/data/colrv1.json
mv "$tmp/$icon" site/assets/icon.png

# The getting-started articles and their specimen lines' fonts, which content/start/ makes pages of: the
# version's own, so the site has the articles the App Store's app has. A tag from before them has none, and
# the site leaves /start/ out.
if git cat-file -e "$tag:Typecask/Articles.json" 2> /dev/null; then
    git archive "$tag" Typecask/Articles.json Typecask/ArticleFonts | tar -x -C "$tmp"
    mv "$tmp/Typecask/Articles.json" site/data/articles.json
    mv "$tmp/Typecask/ArticleFonts" site/static/a
    # As WOFF2, a third to a half smaller; articles.py from this checkout, as it reads any release's cuts.
    scripts/articles.py web site/static/a
    echo "site-catalog.sh: $(python3 -c 'import json, sys; print(len(json.load(sys.stdin)["articles"]))' < site/data/articles.json) articles"
else
    echo "site-catalog.sh: $tag has no articles; /start/ is left out"
fi

# release.json is what the footer cites, so a visitor can tell which version of the app the catalog
# belongs to, and what pages gated on a version (deep links) compare with. The build is the
# testflight-N tag on the same commit, where there is one: a signed tag is listed by its tag object, so
# match the commit it peels to, its ^{} line. fontsTag names the web fonts on R2 that match these fonts,
# for Try It Out.
commit=$(git rev-parse "$tag^{commit}")
version=$(git show "$tag:Typecask.xcodeproj/project.xcproj" | sed -n 's/.*"MARKETING_VERSION": "\([^"]*\)".*/\1/p' | head -1)
build=$(git ls-remote --tags origin 'testflight-*' | awk -v commit="$commit" '$1 == commit { sub(".*testflight-", ""); sub("\\^\\{\\}$", ""); print }' | sort -n | tail -1)
cat > site/data/release.json << JSON
{
  "tag": "$tag",
  "version": "$version",
  "build": "$build",
  "fontsTag": "$fonts_tag",
  "commit": "$commit",
  "date": "$(git log -1 --format=%cs "$commit")"
}
JSON

# Try It Out's web fonts: the manifest scripts/web-fonts.py put on R2 for this version's fonts release.
# Its first form, from before web-fonts.py's MANIFESTS had a number, stands in for a release not converted since:
# that one has no named styles. Without either, as before the Web Fonts workflow has run on it, the pages leave Try
# It Out out.
webfonts=
for folder in manifests/v2 manifests; do
    if [ -n "$fonts_tag" ] && curl -fsS --max-time 60 -o site/data/webfonts.json \
        "https://fonts.typecask.app/$folder/$fonts_tag.json" 2> /dev/null; then
        webfonts=$folder/$fonts_tag.json
        break
    fi
done
if [ -n "$webfonts" ]; then
    echo "site-catalog.sh: web fonts from $webfonts"
else
    echo '{}' > site/data/webfonts.json
    echo "site-catalog.sh: no web fonts for ${fonts_tag:-this tag}; Try It Out is left out" >&2
fi

# The whole families to download: the manifest scripts/family-zips.py published for the same release. Without
# one, or for a font it leaves out, the page links the font's makers.
if [ -n "$fonts_tag" ] && curl -fsS --max-time 60 -o site/data/downloads.json \
    "https://downloads.typecask.app/manifests/$fonts_tag.json" 2> /dev/null; then
    echo "site-catalog.sh: family downloads from $fonts_tag"
else
    echo '{}' > site/data/downloads.json
    echo "site-catalog.sh: no family downloads for ${fonts_tag:-this tag}; pages link the fonts' makers" >&2
fi

# Served too, as typecask.app/release.json, so the Site workflow can tell when a deploy moves the site to
# a new version.
cp site/data/release.json site/static/release.json

# What's New: the notes of every version up to the tag's, as main has them now, so a line can be fixed
# after a release; the fonts each counts are the tag's.
python3 scripts/release-notes.py --site "$tag" > site/data/notes.json

printf 'site-catalog.sh: %s casks, %s previews, %s licenses\n' \
    "$(grep -c '"token"' site/data/catalog.json)" \
    "$(find site/static/p -type f | wc -l | tr -d ' ')" \
    "$(find site/licenses -type f | wc -l | tr -d ' ')"
