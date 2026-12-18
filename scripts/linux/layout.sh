# shellcheck shell=bash
# The files every Linux package shares, whatever the binaries were built
# against: help, desktop entries, icons, the MIME type, docs. Sourced by
# package.sh (bundled Qt) and build-system.sh (system Qt).

LINUX_APPS=(DeepSkyStacker DeepSkyStackerLive DeepSkyStackerCL)

# DSS looks for its help in Help/ next to the executable; DeepSkyStackerLive
# looks directly in its own directory.
install_help() { # DSS_SRC BIN_DIR
	local src="$1" bin="$2" chm
	mkdir -p "$bin/Help"
	for chm in "$src/Help"/*.chm; do
		[ -f "$chm" ] || continue
		install -m644 "$chm" "$bin/Help/"
		ln -sf "Help/$(basename "$chm")" "$bin/$(basename "$chm")"
	done
}

# Desktop entries, icons, MIME type, README and LICENSE below SHARE_DIR
# (<prefix>/share). DSSP_DIR is this repository, for the SVG icon.
install_share() { # DSS_SRC DSSP_DIR SHARE_DIR
	local src="$1" dssp="$2" share="$3"
	local icons="$src/DeepSkyStacker/Icon" hicolor="$share/icons/hicolor"
	mkdir -p "$share/applications" "$share/mime/packages" "$share/doc/deepskystacker" \
		"$hicolor/256x256/apps" "$hicolor/256x256/mimetypes" "$hicolor/scalable/apps"

	install -m644 "$icons/DSS_Iconx256.png" "$hicolor/256x256/apps/deepskystacker.png"
	install -m644 "$dssp/icons/deepskystacker.svg" "$hicolor/scalable/apps/deepskystacker.svg"
	[ -f "$icons/DSSLive.png" ] &&
		install -m644 "$icons/DSSLive.png" "$hicolor/256x256/apps/deepskystacker-live.png"
	[ -f "$icons/DSS_filelist128x128@2x.png" ] &&
		install -m644 "$icons/DSS_filelist128x128@2x.png" "$hicolor/256x256/mimetypes/text-dssfilelist.png"
	[ -f "$src/DeepSkyStacker/com.github.deepskystacker-x-text-dssfilelist.xml" ] &&
		install -m644 "$src/DeepSkyStacker/com.github.deepskystacker-x-text-dssfilelist.xml" "$share/mime/packages/"
	[ -f "$src/LICENSE" ] && install -m644 "$src/LICENSE" "$share/doc/deepskystacker/"
	[ -f "$src/Installers/README.txt" ] && install -m644 "$src/Installers/README.txt" "$share/doc/deepskystacker/"

	cat >"$share/applications/deepskystacker.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=DeepSkyStacker
GenericName=Astronomical image stacker
Comment=Register and stack deep sky astrophotography images
Exec=DeepSkyStacker %F
Icon=deepskystacker
StartupWMClass=fr.free.deepskystacker.DeepSkyStacker
MimeType=text/dssfilelist;
Categories=Graphics;Science;Astronomy;
Terminal=false
EOF
	cat >"$share/applications/deepskystacker-live.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=DeepSkyStacker Live
GenericName=Live astronomical image stacker
Comment=Stack deep sky images while you capture them
Exec=DeepSkyStackerLive
Icon=deepskystacker-live
StartupWMClass=fr.free.deepskystacker.DeepSkyStackerLive
Categories=Graphics;Science;Astronomy;
Terminal=false
EOF
	chmod 644 "$share/applications"/deepskystacker*.desktop
	return 0
}

# The /usr layout: programs and their help in <prefix>/lib/deepskystacker/bin,
# symlinks in <prefix>/bin, the license in <prefix>/share/licenses.
# PRIVATE_DIR must already hold bin/ with the programs.
finish_usr_tree() { # USR_DIR
	local usr="$1" app
	mkdir -p "$usr/bin" "$usr/share/licenses/deepskystacker"
	for app in "${LINUX_APPS[@]}"; do
		ln -sf "../lib/deepskystacker/bin/$app" "$usr/bin/$app"
	done
	ln -sf DeepSkyStackerCL "$usr/bin/DSSCL"
	if [ -f "$usr/share/doc/deepskystacker/LICENSE" ]; then
		mv "$usr/share/doc/deepskystacker/LICENSE" "$usr/share/licenses/deepskystacker/LICENSE"
	fi
}
