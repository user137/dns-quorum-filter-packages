#!/bin/sh
# Downloads the Linux packages of the newest <keep> published releases of the
# main repository up to and including <tag>, one directory per tag in <out>,
# and verifies each (verify-files.sh). Releases without Linux packages (before
# T-313) are skipped. Pre-release tags (with "-") are never taken. With
# DEPLOY=true, <tag> must be the newest such release: an older tag would drop
# newer versions from the repository. Each tag's commit must be on main (an
# attestation names the tag, and a tag can point anywhere); it is written to
# <out>/<tag>/COMMIT. Needs gh and GH_TOKEN.
# Usage: fetch-release.sh <tag> <out> <keep>
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/lib.sh
. "$here/lib.sh"
[ $# -eq 3 ] || die "usage: fetch-release.sh <tag> <out> <keep>"
tag=$1
out=$2
keep=$3
main=${MAIN_REPO:?}
stable='^v[0-9]+\.[0-9]+\.[0-9]+$'
one_line "$tag"
echo "$tag" | grep -Eq "$stable" || die "$tag is not a stable release tag (vX.Y.Z)"

all=$(gh release list --repo "$main" --limit 200 --exclude-drafts --exclude-pre-releases \
    --json tagName --jq '.[].tagName') || die "listing the releases of $main failed"
tags=$(echo "$all" | grep -E "$stable" | sed 's/^v//' | sort -V -r | sed 's/^/v/')
echo "$tags" | grep -qx "$tag" || die "$tag is not a published release of $main"
newest=$(echo "$tags" | head -n 1)
if [ "${DEPLOY:-false}" = true ] && [ "$newest" != "$tag" ]; then
    die "deploy needs the newest release ($newest), not $tag"
fi

mkdir -p "$out"
taken=0
started=false
for t in $tags; do
    [ "$t" = "$tag" ] && started=true
    $started || continue
    [ "$taken" -lt "$keep" ] || break
    assets=$(gh release view "$t" --repo "$main" --json assets --jq '.assets[].name') || die "reading $t failed"
    if ! echo "$assets" | grep -Eq '\.(deb|rpm)$'; then
        echo "skip $t: no Linux packages"
        [ "$t" != "$tag" ] || die "$tag has no Linux packages"
        continue
    fi
    echo "$assets" | grep -qx SHA256SUMS || die "$t has no SHA256SUMS"
    sha=$(gh api "repos/$main/commits/$t" --jq .sha) || die "resolving $t failed"
    on_main=$(gh api "repos/$main/compare/main...$sha" --jq .status) || die "comparing $t with main failed"
    case "$on_main" in
    identical | behind) ;;
    *) die "$t ($sha) is not on main ($on_main)" ;;
    esac
    d=$out/$t
    mkdir -p "$d"
    echo "$sha" > "$d/COMMIT"
    gh release download "$t" --repo "$main" --dir "$d" --pattern '*.deb' --pattern '*.rpm' --pattern SHA256SUMS ||
        die "downloading $t failed"
    sh "$here/verify-files.sh" "$d" "$main" .github/workflows/release.yml "refs/tags/$t" "$sha"
    taken=$((taken + 1))
done
[ "$taken" -gt 0 ] || die "no release with Linux packages"
echo "taken $taken release(s)"
