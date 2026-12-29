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
    if gh release view "$tag" --repo "$self" > /dev/null 2>&1; then
        mkdir -p "$signed/$tag"
        gh release download "$tag" --repo "$self" --dir "$signed/$tag" --pattern '*.rpm' --pattern SHA256SUMS ||
            die "downloading the signed $tag failed"
        sh "$here/verify-files.sh" "$signed/$tag" "$self" .github/workflows/publish.yml refs/heads/main
        echo "reuse signed $tag"
    else
        mkdir -p "$new/$tag"
        cp "$@" "$new/$tag/"
        echo "sign $tag"
    fi
done
