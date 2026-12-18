#!/usr/bin/env bash
# Linux: turns the installed DSS tree into an AppImage, a tarball of the
# AppDir (runs from any folder) and a tarball of a /usr tree.
#
#   package.sh PREFIX SRC QT_KIT TOOLS_DIR OUT_DIR NAME
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DSSP_DIR="$(cd "$HERE/../.." && pwd)"
source "$HERE/../common.sh"
source "$HERE/layout.sh"

PREFIX="$1" SRC="$2" QT_KIT="$3" TOOLS="$4" OUT="$5" NAME="$6"
ARCH="$(host_arch)"
APPS=("${LINUX_APPS[@]}")

# --- linuxdeploy, its Qt plugin and appimagetool -----------------------------
fetch_tool() { # NAME URL
	if [ ! -x "$TOOLS/$1" ]; then
		log "downloading $1"
		curl -fsSL -o "$TOOLS/$1" "$2"
		chmod +x "$TOOLS/$1"
	fi
}
mkdir -p "$TOOLS"
fetch_tool linuxdeploy "https://github.com/linuxdeploy/linuxdeploy/releases/download/continuous/linuxdeploy-$ARCH.AppImage"
fetch_tool linuxdeploy-plugin-qt "https://github.com/linuxdeploy/linuxdeploy-plugin-qt/releases/download/continuous/linuxdeploy-plugin-qt-$ARCH.AppImage"
fetch_tool appimagetool "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-$ARCH.AppImage"
export PATH="$TOOLS:$PATH"
# Containers and CI runners have no FUSE.
export APPIMAGE_EXTRACT_AND_RUN=1

for app in "${APPS[@]}"; do
	[ -x "$PREFIX/$app" ] || die "$PREFIX/$app is missing, did the install step work?"
done

# --- AppDir ------------------------------------------------------------------
WORKDIR="$(dirname "$PREFIX")/appdir-$NAME"
APPDIR="$WORKDIR/DeepSkyStacker.AppDir"
rm -rf "$WORKDIR"
mkdir -p "$APPDIR/usr/bin"
install_share "$SRC" "$DSSP_DIR" "$APPDIR/usr/share"
install_help "$SRC" "$APPDIR/usr/bin"

# AppRun: DeepSkyStacker by default; "live" or "cl" as the first argument (or
# a symlink to the AppImage named after the program) picks the other two.
cat >"$WORKDIR/AppRun" <<'EOF'
#!/bin/sh
HERE="$(dirname "$(readlink -f "$0")")"
BIN="$HERE/usr/bin"
case "${1:-}" in
	live|--live|DeepSkyStackerLive) shift; exec "$BIN/DeepSkyStackerLive" "$@" ;;
	cl|--cl|DeepSkyStackerCL|DSSCL) shift; exec "$BIN/DeepSkyStackerCL" "$@" ;;
	gui|--gui|DeepSkyStacker) shift ;;
esac
case "$(basename "${ARGV0:-$0}")" in
	DeepSkyStackerLive*|dsslive*) exec "$BIN/DeepSkyStackerLive" "$@" ;;
	DeepSkyStackerCL*|DSSCL*|dsscl*) exec "$BIN/DeepSkyStackerCL" "$@" ;;
esac
exec "$BIN/DeepSkyStacker" "$@"
EOF
chmod +x "$WORKDIR/AppRun"

# --- bundle the libraries ----------------------------------------------------
export QMAKE="$QT_KIT/bin/qmake"
export LD_LIBRARY_PATH="$QT_KIT/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
# Wayland next to xcb; Qt falls back to xcb when Wayland does not work.
extra_platforms=""
for p in libqwayland.so libqwayland-egl.so libqwayland-generic.so; do
	[ -f "$QT_KIT/plugins/platforms/$p" ] && extra_platforms="${extra_platforms:+$extra_platforms;}$p"
done
export EXTRA_PLATFORM_PLUGINS="$extra_platforms"
export EXTRA_QT_MODULES="svg;waylandclient"

ld_args=()
for app in "${APPS[@]}"; do ld_args+=(--executable "$PREFIX/$app"); done
log "bundling libraries with linuxdeploy"
(cd "$WORKDIR" && linuxdeploy --appdir "$APPDIR" "${ld_args[@]}" \
	--desktop-file "$APPDIR/usr/share/applications/deepskystacker.desktop" \
	--icon-file "$APPDIR/usr/share/icons/hicolor/256x256/apps/deepskystacker.png" \
	--custom-apprun "$WORKDIR/AppRun" \
	--plugin qt)

# The executables link libstdc++ statically. Qt's copy has to come from the
# host: a bundled libstdc++ older than the host's breaks its GL drivers.
rm -f "$APPDIR"/usr/lib/libstdc++.so* "$APPDIR"/usr/lib/libgcc_s.so*

# Theme support: Qt's own xdg-desktop-portal theme is bundled by linuxdeploy;
# qt6ct (QT_QPA_PLATFORMTHEME=qt6ct) is built here for the bundled Qt.
QT6CT="$("$HERE/qt6ct.sh" "$QT_KIT" "$TOOLS/qt6ct")"
mkdir -p "$APPDIR/usr/plugins/platformthemes" "$APPDIR/usr/plugins/styles"
cp -a "$QT6CT/lib/." "$APPDIR/usr/lib/"
cp -a "$QT6CT/plugins/platformthemes/." "$APPDIR/usr/plugins/platformthemes/"
cp -a "$QT6CT/plugins/styles/." "$APPDIR/usr/plugins/styles/"
install -Dm644 "$QT6CT/COPYING" "$APPDIR/usr/share/doc/qt6ct/copyright"

# Debug info makes up most of a RelWithDebInfo build.
find "$APPDIR/usr" -type f \( -name '*.so*' -o -perm -u+x \) -exec sh -c \
	'file -b "$1" | grep -q "ELF.*not stripped" && strip --strip-unneeded "$1"' _ {} \; 2>/dev/null || true

# --- AppImage ----------------------------------------------------------------
log "building the AppImage"
rm -f "$OUT/$NAME.AppImage"
ARCH="$ARCH" appimagetool --no-appstream "$APPDIR" "$OUT/$NAME.AppImage" >&2

# --- tar.gz 1: the AppDir plus launchers ---------------------------------------
log "building the AppDir tarball"
PORTABLE="$WORKDIR/$NAME"
cp -a "$APPDIR" "$PORTABLE"
for app in "${APPS[@]}"; do
	case "$app" in DeepSkyStackerLive) mode=live ;; DeepSkyStackerCL) mode=cl ;; *) mode=gui ;; esac
	cat >"$PORTABLE/$app" <<EOF
#!/bin/sh
exec "\$(dirname "\$(readlink -f "\$0")")/AppRun" $mode "\$@"
EOF
	chmod +x "$PORTABLE/$app"
done
rm -f "$OUT/$NAME-appdir.tar.gz"
tar -C "$WORKDIR" -czf "$OUT/$NAME-appdir.tar.gz" "$NAME"

# --- tar.gz 2: a /usr tree ----------------------------------------------------
# Unpack into / (or a package's root): the programs and their private copies
# of Qt and the other libraries live in /usr/lib/deepskystacker, so nothing
# clashes with the system's Qt; /usr/bin gets symlinks.
log "building the /usr tarball"
FHS="$WORKDIR/fhs"
PRIV="$FHS/usr/lib/deepskystacker"
mkdir -p "$PRIV"
for d in "$APPDIR/usr"/*; do
	[ "$(basename "$d")" = share ] && continue
	cp -a "$d" "$PRIV/"
done
cp -a "$APPDIR/usr/share" "$FHS/usr/share"
# linuxdeploy drops the copyright file of every bundled library into
# share/doc/<its Debian package>; in a /usr tree they belong to this package.
mkdir -p "$FHS/usr/share/doc/deepskystacker/bundled"
for d in "$FHS/usr/share/doc"/*; do
	[ "$(basename "$d")" = deepskystacker ] || mv "$d" "$FHS/usr/share/doc/deepskystacker/bundled/"
done
finish_usr_tree "$FHS/usr"
rm -f "$OUT/$NAME-usr.tar.gz"
tar -C "$FHS" --owner=0 --group=0 -czf "$OUT/$NAME-usr.tar.gz" usr
rm -rf "$WORKDIR"
