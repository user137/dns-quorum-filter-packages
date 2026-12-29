#!/bin/sh
# Builds the static repository site from already-signed packages:
#   <site>/key.asc
#   <site>/apt/  pool/main/*.deb, dists/stable/{Release,InRelease,Release.gpg},
#                dists/stable/main/binary-{amd64,arm64}/Packages{,.gz},
#                dns-quorum-filter.sources
#   <site>/rpm/  {x86_64,aarch64}/*.rpm + repodata (repomd.xml.asc),
#                dns-quorum-filter.repo
#   <site>/index.html
# Runs in the Ubuntu container (apt-utils, createrepo-c, gnupg).
# Secrets: GPG_SIGNING_KEY, GPG_PASSPHRASE.
# Usage: build-site.sh <public-key-file> <packages-dir> <site-dir> <base-url>
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/lib.sh
. "$here/lib.sh"
[ $# -eq 4 ] || die "usage: build-site.sh <public-key-file> <packages-dir> <site-dir> <base-url>"
pub=$1
in=$2
site=$3
base=${4%/}
case "$base" in https://* | http://*) ;; *) die "the base URL must be http(s): $base" ;; esac
[ ! -e "$site" ] || die "$site already exists"
for tool in apt-ftparchive createrepo_c gpg; do
    command -v "$tool" > /dev/null || die "$tool is not installed"
done

import_key "$pub"
trap forget_key EXIT

mkdir -p "$site/apt/pool/main" "$site/rpm"
install -m 0644 "$pub" "$site/key.asc"
site=$(cd "$site" && pwd)

debs=0
for f in "$in"/*.deb; do
    [ -e "$f" ] || continue
    cp "$f" "$site/apt/pool/main/"
    debs=$((debs + 1))
done
[ "$debs" -gt 0 ] || die "no .deb in $in"

(
    cd "$site/apt"
    for arch in amd64 arm64; do
        d=dists/stable/main/binary-$arch
        mkdir -p "$d"
        apt-ftparchive --arch "$arch" packages pool/main > "$d/Packages"
        gzip -9nk "$d/Packages"
    done
    apt-ftparchive \
        -o APT::FTPArchive::Release::Origin="DNS Quorum Filter" \
        -o APT::FTPArchive::Release::Label="DNS Quorum Filter" \
        -o APT::FTPArchive::Release::Suite=stable \
        -o APT::FTPArchive::Release::Codename=stable \
        -o APT::FTPArchive::Release::Architectures="amd64 arm64" \
        -o APT::FTPArchive::Release::Components=main \
        -o APT::FTPArchive::Release::Description="DNS Quorum Filter server edition" \
        release dists/stable > "$GNUPGHOME/Release"
    mv "$GNUPGHOME/Release" dists/stable/Release
    gpg_sign --clearsign --output dists/stable/InRelease dists/stable/Release
    gpg_sign --armor --detach-sign --output dists/stable/Release.gpg dists/stable/Release
)

rpms=0
for arch in x86_64 aarch64; do
    mkdir -p "$site/rpm/$arch"
    for f in "$in"/*."$arch".rpm; do
        [ -e "$f" ] || continue
        cp "$f" "$site/rpm/$arch/"
        rpms=$((rpms + 1))
    done
    # gz metadata, which EL8's dnf reads; dnf needs no sqlite databases.
    createrepo_c --quiet --no-database --general-compress-type=gz "$site/rpm/$arch"
    gpg_sign --armor --detach-sign --output "$site/rpm/$arch/repodata/repomd.xml.asc" \
        "$site/rpm/$arch/repodata/repomd.xml"
done
[ "$rpms" -gt 0 ] || die "no .rpm in $in"

spaced=$(printf '%s' "$FPR" | sed 's/..../& /g; s/ $//')
for t in apt/dns-quorum-filter.sources rpm/dns-quorum-filter.repo index.html; do
    sed -e "s|@BASE@|$base|g" -e "s|@FPR@|$FPR|g" -e "s|@FPR_SPACED@|$spaced|g" \
        "$here/../templates/$(basename "$t")" > "$site/$t"
done
chmod -R a+rX "$site"
echo "site: $debs .deb, $rpms .rpm, key $FPR"
