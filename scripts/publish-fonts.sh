#!/bin/sh
# Builds the fonts a release ships and publishes them as a GitHub release asset, pinned in
# Typecask/FontsAsset.json for scripts/fetch-fonts-asset.sh to fetch.
#
#   scripts/publish-fonts.sh build   [TAG]          build everything from fonts.lock.json
#   scripts/publish-fonts.sh archive [TAG]          compress Fonts.xcassets into .cache/TAG.tar.zst
#   scripts/publish-fonts.sh upload  [TAG] [BASE]   attach that archive to a release and write the pin
#
# upload's release notes say which casks changed since BASE (default HEAD), from
# scripts/fonts-changelog.py, which also leaves them in .cache/TAG.changes.md for the pull request,
# and the casks lost to a failed build or an undecided license in .cache/TAG.lost.txt. build also
# gathers the downloads the font-sources mirror lacks, and upload adds them to it.
#
# Separate steps so the archive that gets uploaded is the one already built and tried in the
# simulator, and so CI shows each one on its own. TAG defaults to fonts-YYYYMMDD. The GitHub
# workflow in .github/workflows/fonts.yml runs all three.
#
# build trims heavy niche casks, those over 10 MB costing more than MAX_MB_PER_INSTALL (default 0.1)
# per yearly install; set it empty to ship everything. It rewrites Typecask/Catalog.json, Previews/
# and Licenses.deflate, and Licenses/, so commit those with the pin: CI refuses to build when the
# catalog and the asset disagree. JOBS sets how many casks build at once. archive compresses at ZSTD_LEVEL.
set -eu

cd "$(dirname "$0")/.."
STEP="${1:-}"
TAG="${2:-fonts-$(date +%Y%m%d)}"
ARCHIVE=".cache/$TAG.tar.zst"
# What the archive holds, by cask: its assets and On-Demand Resources tag. upload compares it with
# Catalog.json, so metadata-only changes don't force a rebuild.
MANIFEST=".cache/$TAG.assets.json"
# What changed since BASE, as the release notes: scripts/fonts-changelog.py.
CHANGES=".cache/$TAG.changes.md"
assets_manifest() {
    python3 -c 'import json, sys
casks = json.load(open("Typecask/Catalog.json"))["casks"]
json.dump({c["token"]: [c["assets"], c.get("pack")] for c in casks if c["assets"]}, sys.stdout, sort_keys=True)'
}
# GitHub refuses release assets of 2 GiB; uploads near the limit are reported to fail, so leave room.
LIMIT=$((1900 * 1024 * 1024))
# wc rather than stat, whose flags differ between macOS and Linux.
size_of() {
    wc -c < "$1" | tr -d ' '
}

case "$STEP" in
build)
    set -- build
    TRIM="${MAX_MB_PER_INSTALL-0.1}"
    if [ -n "$TRIM" ]; then
        set -- "$@" --max-mb-per-install "$TRIM"
    fi
    if [ -n "${JOBS:-}" ]; then
        set -- "$@" --jobs "$JOBS"
    fi
    export GITHUB_TOKEN="${GITHUB_TOKEN:-$(gh auth token)}"
    uv run --script scripts/build-catalog.py "$@"
    uv run --script scripts/build-catalog.py mirror
    echo "Built Typecask/Fonts.xcassets. Next: $0 archive $TAG"
    ;;
archive)
    mkdir -p .cache
    raw=$(du -sk Typecask/Fonts.xcassets | cut -f1)
    # Long-distance matching finds the glyphs that Nerd Fonts and other patched builds repeat across
    # files: level 12 with it makes 1.44 GB in 36 seconds, where level 19 alone took 7 minutes for
    # 1.45 GB. A 2^27 window is the most a decompressor accepts without being told to, so
    # ci_post_clone.sh's tar --zstd still reads it as is.
    tar -cf - -C Typecask Fonts.xcassets | zstd "-${ZSTD_LEVEL:-12}" --long=27 -T0 -q -f -o "$ARCHIVE"
    size=$(size_of "$ARCHIVE")
    if [ "$size" -gt "$LIMIT" ]; then
        echo "error: $ARCHIVE is $((size / 1024 / 1024)) MiB, over the $((LIMIT / 1024 / 1024)) MiB a" \
            "single release asset can safely carry. Set MAX_MB_PER_INSTALL to trim it." >&2
        exit 1
    fi
    assets_manifest > "$MANIFEST"
    echo "Archived $ARCHIVE: $((size / 1024 / 1024)) MiB from $((raw / 1024)) MiB." \
        "Try it in the simulator, then: $0 upload $TAG"
    ;;
upload)
    if [ ! -f "$ARCHIVE" ]; then
        echo "error: no $ARCHIVE; run $0 build $TAG and $0 archive $TAG first" >&2
        exit 1
    fi
    # The pin is only true if Catalog.json still describes this archive's fonts.
    if [ ! -f "$MANIFEST" ] || [ "$(assets_manifest)" != "$(cat "$MANIFEST")" ]; then
        echo "error: Typecask/Catalog.json no longer matches the fonts in $ARCHIVE; rebuild it" >&2
        exit 1
    fi
    size=$(size_of "$ARCHIVE")
    sha=$(shasum -a 256 "$ARCHIVE" | cut -d' ' -f1)
    casks=$(python3 -c 'import json; print(sum(1 for c in json.load(open("Typecask/Catalog.json"))["casks"] if c["assets"]))')
    # The downloads the mirror lacks go up first: they're what lets a later build from this lock, the
    # one that will be pinned, find files their hosts no longer serve.
    if [ -n "$(ls -A .cache/mirror 2> /dev/null)" ]; then
        notes="Downloads from hosts other than GitHub, named by SHA-256, for scripts/build-catalog.py"
        notes="$notes to build any fonts.lock.json from. Never delete these."
        gh release view font-sources > /dev/null 2>&1 ||
            gh release create font-sources --title "Font sources" --latest=false --notes "$notes"
        gh release upload font-sources .cache/mirror/* --clobber
    fi
    scripts/fonts-changelog.py "${3:-HEAD}" --lost ".cache/$TAG.lost.txt" > "$CHANGES"
    {
        echo "Typecask/Fonts.xcassets for $casks casks, built from Catalog.json. Fetched by scripts/fetch-fonts-asset.sh."
        echo
        cat "$CHANGES"
    } > ".cache/$TAG.notes.md"
    gh release create "$TAG" "$ARCHIVE" --title "Fonts $TAG" --notes-file ".cache/$TAG.notes.md"
    url=$(gh release view "$TAG" --json assets --jq '.assets[0].apiUrl')

    cat > Typecask/FontsAsset.json << EOF
{
  "tag": "$TAG",
  "url": "$url",
  "sha256": "$sha",
  "bytes": $size,
  "casks": $casks
}
EOF
    echo "Pinned $TAG ($((size / 1024 / 1024)) MiB, $casks casks)." \
        "Commit fonts.lock.json, Typecask/Catalog.json, Previews/, Licenses.deflate, Licenses/ and" \
        "FontsAsset.json together."
    ;;
*)
    echo "usage: $0 build|archive|upload [TAG]" >&2
    exit 2
    ;;
esac
