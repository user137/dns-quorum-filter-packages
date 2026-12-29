#!/bin/sh
# For each release directory in <in> (one per tag): if this repository already
# has a release of that tag, its signed .rpm files are downloaded into
# <signed>/<tag> and verified (attested by this repository's publish.yml), so
# a version is signed once and keeps its bytes. Otherwise the release's .rpm
# files are copied to <new>/<tag> to be signed. Needs gh and GH_TOKEN.
# Usage: reuse-signed.sh <in> <signed> <new>
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/lib.sh
. "$here/lib.sh"
[ $# -eq 3 ] || die "usage: reuse-signed.sh <in> <signed> <new>"
in=$1
signed=$2
new=$3
self=${GITHUB_REPOSITORY:?}
for d in "$in"/*/; do
    tag=$(basename "$d")
    set -- "$d"*.rpm
    [ -e "$1" ] || continue
    if err=$(gh release view "$tag" --repo "$self" 2>&1 > /dev/null); then
        mkdir -p "$signed/$tag"
        gh release download "$tag" --repo "$self" --dir "$signed/$tag" --pattern '*.rpm' --pattern SHA256SUMS ||
            die "downloading the signed $tag failed"
        sh "$here/verify-files.sh" "$signed/$tag" "$self" .github/workflows/publish.yml refs/heads/main
        # The kept release must hold exactly this release's .rpm files.
        want=$(find "$d" -maxdepth 1 -name "*.rpm" -exec basename {} \; | sort)
        got=$(find "$signed/$tag" -maxdepth 1 -name "*.rpm" -exec basename {} \; | sort)
        [ "$want" = "$got" ] || die "the signed release $tag holds other .rpm files than $tag; delete it to sign again"
        echo "reuse signed $tag"
    elif echo "$err" | grep -qi 'release not found'; then
        mkdir -p "$new/$tag"
        cp "$@" "$new/$tag/"
        echo "sign $tag"
    else
        die "looking up the signed release $tag failed: $err"
    fi
done
