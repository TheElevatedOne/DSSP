#!/usr/bin/env bash
# macOS: ad-hoc signs the deployed app bundles and zips them.
#
#   package.sh PREFIX BUILD_DIR OUT_DIR NAME
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/../common.sh"

PREFIX="$1" BUILD="$2" OUT="$3" NAME="$4"

STAGING="$(dirname "$PREFIX")/zip-$NAME"
rm -rf "$STAGING"
mkdir -p "$STAGING/$NAME"

for app in DeepSkyStacker DeepSkyStackerLive; do
	bundle="$PREFIX/$app.app"
	[ -d "$bundle" ] || bundle="$(find "$PREFIX" "$BUILD" -maxdepth 3 -name "$app.app" -type d | head -n1)"
	[ -d "$bundle" ] || die "$app.app not found under $PREFIX or $BUILD"
	log "signing $app.app (ad-hoc)"
	ditto "$bundle" "$STAGING/$NAME/$app.app"
	# Debug info makes up most of a RelWithDebInfo build.
	find "$STAGING/$NAME/$app.app/Contents/MacOS" -type f -perm -u+x -exec strip -S {} \; 2>/dev/null || true
	codesign --force --deep --sign - "$STAGING/$NAME/$app.app"
	codesign --verify --deep --strict "$STAGING/$NAME/$app.app"
done

for f in LICENSE README.txt; do [ -f "$PREFIX/$f" ] && cp "$PREFIX/$f" "$STAGING/$NAME/"; done
cat >"$STAGING/$NAME/READ ME FIRST.txt" <<'EOF'
DeepSkyStacker portable build (not signed by Apple)

1. Move DeepSkyStacker.app and DeepSkyStackerLive.app anywhere you like,
   e.g. /Applications or a folder on an external drive.
2. macOS quarantines downloaded apps that are not notarised. Remove the
   quarantine flag once, in Terminal:

       xattr -dr com.apple.quarantine /path/to/DeepSkyStacker.app /path/to/DeepSkyStackerLive.app

   (or right-click the app, choose Open, then confirm in System Settings >
   Privacy & Security).

The command line tool is inside the bundle:

    /path/to/DeepSkyStacker.app/Contents/MacOS/DeepSkyStackerCL
EOF

log "zipping"
rm -f "$OUT/$NAME.zip"
(cd "$STAGING" && ditto -c -k --sequesterRsrc --keepParent "$NAME" "$OUT/$NAME.zip")
rm -rf "$STAGING"
