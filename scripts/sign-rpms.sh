#!/bin/sh
# Signs every .rpm in <dir> in place and checks each signature against
# <public-key-file> in a scratch rpm database. Runs in the Fedora container
# (rpm-sign, gnupg2). Secrets: GPG_SIGNING_KEY, GPG_PASSPHRASE.
# Usage: sign-rpms.sh <public-key-file> <dir>
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/lib.sh
. "$here/lib.sh"
[ $# -eq 2 ] || die "usage: sign-rpms.sh <public-key-file> <dir>"
pub=$1
dir=$2
command -v rpmsign > /dev/null || die "rpmsign is not installed"
set -- "$dir"/*.rpm
[ -e "$1" ] || die "no .rpm in $dir"

import_key "$pub"
trap forget_key EXIT
rpmsign --define "_gpg_name $FPR" --define "_openpgp_sign_id $FPR" --define "_gpg_path $GNUPGHOME" \
    --define "_gpg_sign_cmd_extra_args --pinentry-mode loopback --passphrase-file $PASSFILE" \
    --addsign "$@"

db=$(mktemp -d)
rpm --dbpath "$db" --import "$pub"
keyid=$(printf '%s' "$FPR" | tail -c 16 | tr 'A-F' 'a-f')
for f in "$@"; do
    out=$(rpm --dbpath "$db" --checksig "$f")
    echo "$out"
    case "$out" in *"signatures OK"*) ;; *) die "$f: signature not verified" ;; esac
    rpm -qp --qf '%{RSAHEADER:pgpsig}\n' "$f" | grep -qi "$keyid" || die "$f is not signed by $FPR"
done
rm -rf "$db"
