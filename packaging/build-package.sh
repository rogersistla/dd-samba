#!/bin/sh
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Build the dd-samba package on ai-pkgbuild-lts-01 (the pkgsrc build zone).
#
#   packaging/build-package.sh [repo-host]
#
# Default build host: root@10.255.4.84 (ai-pkgbuild-lts-01), pkgsrc tree at
# /opt/pkgsrc.  Copies pkgsrc/dd-samba there as /opt/pkgsrc/dipdap/dd-samba,
# runs "bmake clean package", and copies the unsigned package back to the
# project directory.
#
# Output (build host): /opt/pkgsrc/packages/All/dd-samba-<version>.tgz
# Output (here):       ./dd-samba-<version>.tgz
#
# Signing and publishing are separate steps (see README.md).
set -eu

VERSION=${VERSION:-4.21.9nb3}
BUILD_HOST=${1:-${BUILD_HOST:-root@10.255.4.84}}
PKGSRCDIR=${PKGSRCDIR:-/opt/pkgsrc}
PKGDIR=$PKGSRCDIR/dipdap/dd-samba
SRC=$(cd "$(dirname "$0")/.." && pwd)

echo "== copying pkgsrc/dd-samba to $BUILD_HOST:$PKGDIR"
tar czf - -C "$SRC/pkgsrc" dd-samba | \
    ssh "$BUILD_HOST" "set -eu; rm -rf '$PKGDIR'; mkdir -p '$PKGSRCDIR/dipdap'; tar xzf - -C '$PKGSRCDIR/dipdap'"

echo "== checking the patched gnutls is installed on the build host"
ssh "$BUILD_HOST" "pkg_info -e 'gnutls>=3.8.11nb2' >/dev/null 2>&1" || {
	echo "gnutls>=3.8.11nb2 is missing on $BUILD_HOST;" >&2
	echo "build and install it first, see packaging/gnutls-fix/README.md" >&2
	exit 1
}

echo "== building (bmake clean package)"
ssh "$BUILD_HOST" "set -eu; cd '$PKGDIR' && bmake clean && bmake package"

PKG=$PKGSRCDIR/packages/All/dd-samba-$VERSION.tgz
echo "== fetching $PKG"
scp -q "$BUILD_HOST:$PKG" "$SRC/dd-samba-$VERSION.tgz"
ls -l "$SRC/dd-samba-$VERSION.tgz"
ssh "$BUILD_HOST" "digest sha256 '$PKG'"
