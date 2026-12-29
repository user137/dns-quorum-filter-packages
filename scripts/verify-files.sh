#!/bin/sh
# Checks a set of release files before anything is signed: every .deb/.rpm is
# listed in the set's SHA256SUMS with a matching hash, and carries a build
# provenance attestation from <repo>'s <workflow> on GitHub-hosted runners for
# <source-ref> (and, if given, built from commit <source-digest>). Needs gh and
# GH_TOKEN.
# Usage: verify-files.sh <dir> <repo> <workflow-path> <source-ref> [<source-digest>]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/lib.sh
. "$here/lib.sh"
[ $# -eq 4 ] || [ $# -eq 5 ] || die "usage: verify-files.sh <dir> <repo> <workflow-path> <source-ref> [<source-digest>]"
dir=$1
repo=$2
workflow=$3
ref=$4
digest=${5:-}
[ -f "$dir/SHA256SUMS" ] || die "$dir has no SHA256SUMS"
n=0
for f in "$dir"/*.deb "$dir"/*.rpm; do
    [ -e "$f" ] || continue
    name=$(basename "$f")
    want=$(awk -v n="$name" '{ f = $2; sub(/^\*/, "", f) } f == n { print $1 }' "$dir/SHA256SUMS")
    [ -n "$want" ] || die "$name is not in SHA256SUMS"
    got=$(sha256sum "$f" | cut -d' ' -f1)
    [ "$got" = "$want" ] || die "$name: SHA-256 $got, SHA256SUMS says $want"
    gh attestation verify "$f" --repo "$repo" --cert-identity "https://github.com/$repo/$workflow@$ref" \
        --source-ref "$ref" ${digest:+--source-digest "$digest"} --deny-self-hosted-runners > /dev/null ||
        die "$name: no valid attestation from $repo/$workflow at $ref"
    echo "verified $name ($ref)"
    n=$((n + 1))
done
[ "$n" -gt 0 ] || die "no .deb or .rpm in $dir"
