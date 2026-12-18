#!/usr/bin/env bash
# Linux: builds the qt6ct platform theme and style plugins against the Qt that
# gets bundled, so the portable packages follow the colours, fonts and icon
# theme set up with qt6ct (QT_QPA_PLATFORMTHEME=qt6ct). The system's own
# qt6ct plugin cannot be used: it only loads into the Qt it was built for.
#
#   qt6ct.sh QT_KIT WORK_DIR     prints the directory holding lib/, plugins/
#                                and COPYING
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/../common.sh"

QT_KIT="$1" WORK="$2"

QT6CT_VERSION="${QT6CT_VERSION:-0.11}"
QT6CT_SHA256="${QT6CT_SHA256:-32cd06cb4e801362676194ec6c3378498c81eb9484c57870fee3f7d5952ebe1f}"
QT6CT_URL="https://www.opencode.net/trialuser/qt6ct/-/archive/$QT6CT_VERSION/qt6ct-$QT6CT_VERSION.tar.gz"

sha256_of() {
	if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
	else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

mkdir -p "$WORK"
TARBALL="${QT6CT_TARBALL:-$WORK/qt6ct-$QT6CT_VERSION.tar.gz}"
if [ ! -f "$TARBALL" ] || [ "$(sha256_of "$TARBALL")" != "$QT6CT_SHA256" ]; then
	log "downloading qt6ct $QT6CT_VERSION"
	curl -fsSL --retry 3 --retry-delay 5 -o "$TARBALL.part" "$QT6CT_URL"
	[ "$(sha256_of "$TARBALL.part")" = "$QT6CT_SHA256" ] || die "qt6ct tarball: checksum mismatch"
	mv "$TARBALL.part" "$TARBALL"
fi

# One build per Qt kit: the plugins only load into the Qt they were built for.
KEY="$(printf '%s' "$QT6CT_VERSION $QT_KIT $(cksum <"$HERE/qt6ct-colorscheme.patch")" | cksum | cut -d' ' -f1)"
SRC="$WORK/src-$KEY" BUILD="$WORK/build-$KEY" OUT="$WORK/out-$KEY"
if [ ! -f "$OUT/plugins/platformthemes/libqt6ct.so" ]; then
	log "building qt6ct $QT6CT_VERSION"
	rm -rf "$SRC" "$BUILD" "$OUT"
	mkdir -p "$SRC" "$OUT/lib" "$OUT/plugins/platformthemes" "$OUT/plugins/styles"
	tar -xzf "$TARBALL" -C "$SRC" --strip-components=1
	# qt6ct does not say whether its palette is dark; DSS picks its own
	# panel and link colours from that.
	patch -d "$SRC" -p1 -s <"$HERE/qt6ct-colorscheme.patch"
	# Static libstdc++ like the programs themselves, and an rpath that finds
	# libqt6ct-common in lib/ from plugins/<kind>/.
	cmake -S "$SRC" -B "$BUILD" -G Ninja -Wno-dev \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_PREFIX_PATH="$QT_KIT" \
		-DCMAKE_SHARED_LINKER_FLAGS="-static-libstdc++ -static-libgcc" \
		-DCMAKE_MODULE_LINKER_FLAGS="-static-libstdc++ -static-libgcc" \
		-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON \
		-DCMAKE_INSTALL_RPATH='$ORIGIN/../../lib' >&2
	cmake --build "$BUILD" --target qt6ct-common qt6ct-qtplugin qt6ct-style >&2
	find "$BUILD" -name 'libqt6ct-common.so.*' -exec cp -a {} "$OUT/lib/" \;
	find "$BUILD" -name libqt6ct.so -exec cp -a {} "$OUT/plugins/platformthemes/" \;
	find "$BUILD" -name libqt6ct-style.so -exec cp -a {} "$OUT/plugins/styles/" \;
	cp "$SRC/COPYING" "$OUT/COPYING"
	[ -f "$OUT/plugins/platformthemes/libqt6ct.so" ] && [ -f "$OUT/plugins/styles/libqt6ct-style.so" ] \
		|| die "the qt6ct build did not produce its plugins"
fi
echo "$OUT"
