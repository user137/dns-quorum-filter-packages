#!/bin/sh
# Adds the repository with the README's commands and installs a package, as
# root inside a clean distribution container. With two or more versions in the
# repository it also installs the oldest, upgrades to the newest and goes back.
# Env: BASE (where the site is served), PKG (package name), CHECK (a command
# that must succeed after install, optional), PROD_BASE (the URL written in the
# site's .sources/.repo; replaced by BASE when they differ), EXPECT_FAIL=1 (the
# metadata is tampered with: the repository must be refused), EXPECT (see below).
set -eu
: "${BASE:?}" "${PKG:?}"
PROD_BASE=${PROD_BASE:-$BASE}
fail() {
    echo "client-test: $*" >&2
    exit 1
}

if command -v apt-get > /dev/null; then
    export DEBIAN_FRONTEND=noninteractive
    # The README's commands, without sudo.
    apt-get update -q && apt-get install -y -q ca-certificates curl
    install -d -m 0755 /etc/apt/keyrings
    curl -fsSL "$BASE/key.asc" -o /etc/apt/keyrings/dns-quorum-filter.asc
    curl -fsSL "$BASE/apt/dns-quorum-filter.sources" -o /etc/apt/sources.list.d/dns-quorum-filter.sources
    sed -i "s|$PROD_BASE|$BASE|g" /etc/apt/sources.list.d/dns-quorum-filter.sources
    if [ "${EXPECT_FAIL:-0}" = 1 ]; then
        if apt-get update -q > /tmp/update.log 2>&1; then cat /tmp/update.log; fail "apt accepted tampered metadata"; fi
        cat /tmp/update.log
        grep -Eq 'BADSIG|NO_PUBKEY|is not signed|signature verification failed|manipulated' /tmp/update.log ||
            fail "apt failed, but not on the signature"
        echo "client-test: tampered metadata refused, as expected"
        exit 0
    fi
    apt-get update -q
    versions=$(apt-cache madison "$PKG" | awk '{ print $3 }' | sort -V)
    [ -n "$versions" ] || fail "$PKG is not in the repository"
    oldest=$(echo "$versions" | head -n 1)
    newest=$(echo "$versions" | tail -n 1)
    installed() { dpkg-query -W -f '${Version}' "$PKG"; }
    if [ "$oldest" != "$newest" ]; then
        apt-get install -y -q "$PKG=$oldest"
        [ "$(installed)" = "$oldest" ] || fail "expected $oldest"
        apt-get install -y -q --only-upgrade "$PKG"
        [ "$(installed)" = "$newest" ] || fail "upgrade did not reach $newest"
        apt-get install -y -q --allow-downgrades "$PKG=$oldest"
        [ "$(installed)" = "$oldest" ] || fail "downgrade did not reach $oldest"
        apt-get install -y -q --only-upgrade "$PKG"
    else
        echo "client-test: one version ($newest), upgrade not tested"
        apt-get install -y -q "$PKG"
    fi
    [ "$(installed)" = "$newest" ] || fail "expected $newest"
elif command -v dnf > /dev/null; then
    command -v curl > /dev/null || dnf install -y -q curl
    curl -fsSL "$BASE/rpm/dns-quorum-filter.repo" -o /etc/yum.repos.d/dns-quorum-filter.repo
    sed -i "s|$PROD_BASE|$BASE|g" /etc/yum.repos.d/dns-quorum-filter.repo
    if [ "${EXPECT_FAIL:-0}" = 1 ]; then
        # Fedora's default skip_if_unavailable=True would turn a refused repository into a warning.
        if dnf -y --setopt=skip_if_unavailable=False --disablerepo='*' --enablerepo=dns-quorum-filter makecache \
            > /tmp/makecache.log 2>&1; then
            cat /tmp/makecache.log
            fail "dnf accepted tampered metadata"
        fi
        cat /tmp/makecache.log
        grep -Eqi 'repomd.xml (GPG )?signature|Bad (PGP|GPG) signature' /tmp/makecache.log ||
            fail "dnf failed, but not on the signature"
        echo "client-test: tampered metadata refused, as expected"
        exit 0
    fi
    dnf -y --setopt=skip_if_unavailable=False --disablerepo='*' --enablerepo=dns-quorum-filter makecache
    versions=$(dnf -q --disablerepo='*' --enablerepo=dns-quorum-filter list --showduplicates "$PKG" 2> /dev/null |
        awk -v p="$PKG." 'index($1, p) == 1 { print $2 }' | sort -V)
    [ -n "$versions" ] || fail "$PKG is not in the repository"
    oldest=$(echo "$versions" | head -n 1)
    newest=$(echo "$versions" | tail -n 1)
    installed() { rpm -q --qf '%{VERSION}-%{RELEASE}' "$PKG"; }
    if [ "$oldest" != "$newest" ]; then
        dnf install -y -q "$PKG-$oldest"
        [ "$(installed)" = "$oldest" ] || fail "expected $oldest"
        dnf upgrade -y -q "$PKG"
        [ "$(installed)" = "$newest" ] || fail "upgrade did not reach $newest"
        dnf downgrade -y -q "$PKG-$oldest"
        [ "$(installed)" = "$oldest" ] || fail "downgrade did not reach $oldest"
        dnf upgrade -y -q "$PKG"
    else
        echo "client-test: one version ($newest), upgrade not tested"
        dnf install -y -q "$PKG"
    fi
    [ "$(installed)" = "$newest" ] || fail "expected $newest"
else
    fail "neither apt-get nor dnf"
fi

# EXPECT: the version the repository must offer as the newest (the live check
# after a deploy, so a CDN still serving the previous site does not pass).
if [ -n "${EXPECT:-}" ]; then
    case "$newest" in
    "$EXPECT" | "$EXPECT"-*) ;;
    *) fail "the newest version is $newest, expected $EXPECT" ;;
    esac
fi
if [ -n "${CHECK:-}" ]; then
    sh -c "$CHECK"
fi
echo "client-test: $PKG $newest installed from the repository"
