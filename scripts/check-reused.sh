#!/bin/sh
# Checks that kept signed .rpm files still belong to this release: each one's
# header digest (unchanged by signing) equals that of the release file of the
# same name in <unsigned>, and its signature verifies against <public-key-file>
# in a scratch rpm database. Runs in the Fedora container (rpm).
# Usage: check-reused.sh <public-key-file> <unsigned-dir> <signed-dir>
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/lib.sh
. "$here/lib.sh"
[ $# -eq 3 ] || die "usage: check-reused.sh <public-key-file> <unsigned-dir> <signed-dir>"
pub=$1
unsigned=$2
signed=$3
db=$(mktemp -d)
trap 'rm -rf "$db"' EXIT
rpm --dbpath "$db" --import "$pub"
n=0
for f in "$signed"/*.rpm; do
    [ -e "$f" ] || continue
    name=$(basename "$f")
    [ -e "$unsigned/$name" ] || die "$name is not a file of this release"
    a=$(rpm -qp --nosignature --qf '%{SHA256HEADER}' "$unsigned/$name")
    b=$(rpm -qp --nosignature --qf '%{SHA256HEADER}' "$f")
    [ -n "$a" ] && [ "$a" = "$b" ] || die "$name: the kept signed file is another build than the release's"
    rpm --dbpath "$db" --checksig "$f" | grep -q 'signatures OK' || die "$name: signature does not verify"
    echo "reused $name matches the release"
    n=$((n + 1))
done
[ "$n" -gt 0 ] || die "no .rpm in $signed"
