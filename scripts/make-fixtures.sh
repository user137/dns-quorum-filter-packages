#!/bin/sh
# Builds tiny stand-in packages "dqf-fixture" 1.0 and 1.1 for every
# architecture, so the selftest exercises signing, metadata, install, upgrade
# and downgrade without a real release.
#   make-fixtures.sh deb <out>   (needs dpkg-deb)
#   make-fixtures.sh rpm <out>   (needs rpmbuild; the Fedora container)
set -eu
[ $# -eq 2 ] || { echo "usage: make-fixtures.sh <deb|rpm> <out>" >&2; exit 64; }
kind=$1
out=$2
mkdir -p "$out"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

for version in 1.0 1.1; do
    case "$kind" in
    deb)
        for arch in amd64 arm64; do
            root=$work/deb-$version-$arch
            mkdir -p "$root/DEBIAN" "$root/usr/bin"
            printf '#!/bin/sh\necho "dqf-fixture %s"\n' "$version" > "$root/usr/bin/dqf-fixture"
            chmod 0755 "$root/usr/bin/dqf-fixture"
            cat > "$root/DEBIAN/control" <<EOF
Package: dqf-fixture
Version: $version
Architecture: $arch
Maintainer: DNS Quorum Filter <user137@users.noreply.github.com>
Description: selftest stand-in for dnsqb-service
EOF
            dpkg-deb --root-owner-group -b "$root" "$out/dqf-fixture_${version}_$arch.deb" > /dev/null
        done
        ;;
    rpm)
        spec=$work/dqf-fixture.spec
        cat > "$spec" <<'EOF'
Name:      dqf-fixture
Version:   %{_version}
Release:   1
Summary:   selftest stand-in for dnsqb-service
License:   Apache-2.0
%global debug_package %{nil}
%description
selftest stand-in for dnsqb-service
%install
mkdir -p %{buildroot}%{_bindir}
printf '#!/bin/sh\necho "dqf-fixture %{_version}"\n' > %{buildroot}%{_bindir}/dqf-fixture
chmod 0755 %{buildroot}%{_bindir}/dqf-fixture
%files
%{_bindir}/dqf-fixture
EOF
        for arch in x86_64 aarch64; do
            rpmbuild -bb --quiet --target "$arch" --define "_topdir $work/rpm" --define "_version $version" "$spec"
        done
        cp "$work"/rpm/RPMS/*/*.rpm "$out/"
        ;;
    *)
        echo "unknown kind: $kind" >&2
        exit 64
        ;;
    esac
done
ls -l "$out"
