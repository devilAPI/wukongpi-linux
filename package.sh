#!/bin/sh
# Stage a self-contained kernel payload for install.sh.
set -eu

ROOT="$(cd "$(dirname "$0")" && pwd)"
STAGE="$ROOT/stage"
LINUX="$ROOT/linux"

cd "$LINUX"

# KVER must be the version the kernel actually reports, otherwise the module
# tree is staged under the wrong /lib/modules name. LOCALVERSION= keeps
# scripts/setlocalversion from appending "-dirty". An explicit KVER (the
# Makefile passes one) is checked, not trusted: a mismatched KVER silently
# produces a payload whose module tree install.sh cannot find.
built=$(make -s ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- LOCALVERSION= kernelrelease)
if [ -n "${KVER:-}" ] && [ "$KVER" != "$built" ]; then
	echo "!! KVER=$KVER but this tree build reports $built" >&2
	echo "!! refusing to package a payload with a mismatched module tree" >&2
	exit 1
fi
KVER="$built"

rm -rf "$STAGE"
mkdir -p "$STAGE/lib/modules"

echo ">> installing modules into $STAGE"
make ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- LOCALVERSION= \
	INSTALL_MOD_PATH="$STAGE" INSTALL_MOD_STRIP=1 modules_install

cp arch/arm/boot/zImage "$STAGE/"
cp arch/arm/boot/dts/allwinner/sun8i-h2-plus-wukongpi.dtb "$STAGE/"
cp .config "$STAGE/config-$KVER"
cp System.map "$STAGE/System.map-$KVER" 2>/dev/null || true

rm -f "$STAGE/lib/modules/$KVER/build" "$STAGE/lib/modules/$KVER/source"

tar -C "$STAGE" -czf "$ROOT/wukongpi-6.18-kernel.tar.gz" .
# Relative name inside the checksum file, so `sha256sum -c` works from the
# directory a release asset was downloaded into.
(cd "$ROOT" && sha256sum wukongpi-6.18-kernel.tar.gz > wukongpi-6.18-kernel.tar.gz.sha256)

echo ">> payload: $ROOT/wukongpi-6.18-kernel.tar.gz"
du -sh "$ROOT/wukongpi-6.18-kernel.tar.gz"
