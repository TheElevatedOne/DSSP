#!/usr/bin/env bash
# Linux: turns the installed DSS tree into an AppImage, a tarball of the
# AppDir (runs from any folder) and a tarball of a /usr tree.
#
#   package.sh PREFIX SRC QT_KIT TOOLS_DIR OUT_DIR NAME
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/../common.sh"

PREFIX="$1" SRC="$2" QT_KIT="$3" TOOLS="$4" OUT="$5" NAME="$6"
ARCH="$(host_arch)"
APPS=(DeepSkyStacker DeepSkyStackerLive DeepSkyStackerCL)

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
mkdir -p "$APPDIR/usr/bin" "$APPDIR/usr/share/applications" "$APPDIR/usr/share/mime/packages" \
	"$APPDIR/usr/share/icons/hicolor/256x256/apps" "$APPDIR/usr/share/icons/hicolor/256x256/mimetypes" \
	"$APPDIR/usr/share/doc/deepskystacker"

ICONS="$SRC/DeepSkyStacker/Icon"
cp "$ICONS/DSS_Iconx256.png" "$APPDIR/usr/share/icons/hicolor/256x256/apps/deepskystacker.png"
mkdir -p "$APPDIR/usr/share/icons/hicolor/scalable/apps"
cp "$HERE/../../icons/deepskystacker.svg" "$APPDIR/usr/share/icons/hicolor/scalable/apps/deepskystacker.svg"
cp "$ICONS/DSSLive.png" "$APPDIR/usr/share/icons/hicolor/256x256/apps/deepskystacker-live.png" 2>/dev/null || true
cp "$ICONS/DSS_filelist128x128@2x.png" "$APPDIR/usr/share/icons/hicolor/256x256/mimetypes/text-dssfilelist.png" 2>/dev/null || true
[ -f "$PREFIX/com.github.deepskystacker-x-text-dssfilelist.xml" ] &&
	cp "$PREFIX/com.github.deepskystacker-x-text-dssfilelist.xml" "$APPDIR/usr/share/mime/packages/"
for f in LICENSE README.txt; do [ -f "$PREFIX/$f" ] && cp "$PREFIX/$f" "$APPDIR/usr/share/doc/deepskystacker/"; done

# DSS looks for its help next to the executable.
if [ -d "$PREFIX/Help" ]; then
	cp -r "$PREFIX/Help" "$APPDIR/usr/bin/Help"
	# DeepSkyStackerLive looks for it directly in its own directory.
	for chm in "$APPDIR/usr/bin/Help"/*.chm; do
		ln -sf "Help/$(basename "$chm")" "$APPDIR/usr/bin/$(basename "$chm")"
	done
fi

cat >"$APPDIR/usr/share/applications/deepskystacker.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=DeepSkyStacker
GenericName=Astronomical image stacker
Comment=Register and stack deep sky astrophotography images
Exec=DeepSkyStacker %F
Icon=deepskystacker
MimeType=text/dssfilelist;
Categories=Graphics;Science;Astronomy;
Terminal=false
EOF

cat >"$APPDIR/usr/share/applications/deepskystacker-live.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=DeepSkyStacker Live
GenericName=Live astronomical image stacker
Comment=Stack deep sky images while you capture them
Exec=DeepSkyStackerLive
Icon=deepskystacker-live
Categories=Graphics;Science;Astronomy;
Terminal=false
EOF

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
mkdir -p "$PRIV" "$FHS/usr/bin"
for d in "$APPDIR/usr"/*; do
	[ "$(basename "$d")" = share ] && continue
	cp -a "$d" "$PRIV/"
done
cp -a "$APPDIR/usr/share" "$FHS/usr/share"
for app in "${APPS[@]}"; do
	ln -s "../lib/deepskystacker/bin/$app" "$FHS/usr/bin/$app"
done
ln -s DeepSkyStackerCL "$FHS/usr/bin/DSSCL"
mkdir -p "$FHS/usr/share/licenses/deepskystacker"
if [ -f "$FHS/usr/share/doc/deepskystacker/LICENSE" ]; then
	mv "$FHS/usr/share/doc/deepskystacker/LICENSE" "$FHS/usr/share/licenses/deepskystacker/LICENSE"
fi
rm -f "$OUT/$NAME-usr.tar.gz"
tar -C "$FHS" --owner=0 --group=0 -czf "$OUT/$NAME-usr.tar.gz" usr
rm -rf "$WORKDIR"
