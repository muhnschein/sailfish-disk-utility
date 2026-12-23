#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
: "${SDK_IMAGE:?}" "${TARGET:?}"
name=sailfish-disk-utility

if [ "${1:-}" != --in-sdk ]; then
    root=$(cd "$(dirname "$0")/../.." && pwd)
    work=$(mktemp -d)
    trap 'rm -rf "$work" 2>/dev/null || sudo rm -rf "$work"' EXIT
    (cd "$root" && cp -R --parents RPMS tools/ci "$work/")
    chmod -R a+rwX "$work"
    docker run --rm -e TARGET -e SDK_IMAGE -v "$work:/home/mersdk/src" -w /home/mersdk/src \
        "$SDK_IMAGE" sh tools/ci/check-rpm.sh --in-sdk
    exit 0
fi

status=0
fail() {
    echo "FAIL: $1"
    status=1
}

rpm=$(find RPMS -name "$name-*.aarch64.rpm" ! -name '*-debug*')
[ -f "$rpm" ] || { echo "FAIL: want one $name package in RPMS, found: ${rpm:-none}"; exit 1; }
echo "== $rpm"
rpm -qp --requires "$rpm" | sed 's/^/  requires: /'

work=$(mktemp -d)
(cd "$work" && rpm2cpio "$OLDPWD/$rpm" | cpio -idm --quiet)
bin=$work/usr/bin/$name
if readelf -d "$bin" | grep -E 'RPATH|RUNPATH'; then
    fail "binary carries a library search path"
fi
tls_align=$(readelf -lW "$bin" | awk '$1 == "TLS" { print $NF }')
[ $((tls_align)) -ge 128 ] || fail "TLS segment alignment is ${tls_align:-missing}, needs 128 (libhybris)"

nm -D "$bin" | grep -q ' T main$' || fail "main is not exported (the silica-qt5 booster cannot start it)"

sb2 -t "$TARGET" -m sdk-install -R zypper --non-interactive in --allow-unsigned-rpm "$rpm"
libraries=$(sb2 -t "$TARGET" ldd "/usr/bin/$name")
echo "$libraries"
if echo "$libraries" | grep 'not found'; then
    fail "unresolved libraries"
fi
rm -rf "$work"
exit $status
