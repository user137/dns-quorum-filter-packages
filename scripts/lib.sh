# shellcheck shell=sh
# Shared helpers, sourced by the other scripts.

die() {
    echo "error: $*" >&2
    exit 1
}

# import_key <public-key-file>
# Imports $GPG_SIGNING_KEY (armored secret key) into a fresh GNUPGHOME and
# checks it is the key in <public-key-file>, so a wrong secret never signs.
# Sets GNUPGHOME, FPR and PASSFILE. The passphrase goes to a 0600 file, never
# to an argument list.
import_key() {
    : "${GPG_SIGNING_KEY:?GPG_SIGNING_KEY is not set}"
    : "${GPG_PASSPHRASE:?GPG_PASSPHRASE is not set}"
    GNUPGHOME=$(mktemp -d)
    export GNUPGHOME
    chmod 700 "$GNUPGHOME"
    echo allow-loopback-pinentry > "$GNUPGHOME/gpg-agent.conf"
    FPR=$(gpg --batch --show-keys --with-colons "$1" | awk -F: '$1 == "fpr" { print $10; exit }')
    [ -n "$FPR" ] || die "no key in $1"
    printf '%s\n' "$GPG_SIGNING_KEY" | gpg --batch --quiet --import
    secrets=$(gpg --batch --list-secret-keys --with-colons | awk -F: '$1 == "sec"' | wc -l)
    [ "$secrets" -eq 1 ] || die "GPG_SIGNING_KEY holds $secrets secret keys, expected 1"
    got=$(gpg --batch --list-secret-keys --with-colons | awk -F: '$1 == "fpr" { print $10; exit }')
    [ "$got" = "$FPR" ] || die "the signing key is $got, $1 is $FPR"
    PASSFILE=$GNUPGHOME/passphrase
    (umask 077 && printf '%s' "$GPG_PASSPHRASE" > "$PASSFILE")
}

forget_key() {
    if [ -n "${GNUPGHOME:-}" ] && [ -d "$GNUPGHOME" ]; then
        # The agent may already be gone; the directory is removed either way.
        gpgconf --kill all || true
        rm -rf "$GNUPGHOME"
    fi
}

gpg_sign() {
    gpg --batch --yes --pinentry-mode loopback --passphrase-file "$PASSFILE" --local-user "$FPR" "$@"
}

# Refuses a value with a line break: grep -x checks each line on its own.
one_line() {
    case "$1" in
    *'
'*) die "the value has a line break" ;;
    esac
}
