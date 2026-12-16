#!/usr/bin/env bash
# Windows (Git Bash): makes the installed tree self-contained and zips it.
#
#   package.sh PREFIX OUT_DIR NAME
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/../common.sh"

PREFIX="$1" OUT="$2" NAME="$3"

STAGING="$(dirname "$PREFIX")/zip-$NAME"
rm -rf "$STAGING"
mkdir -p "$STAGING"
cp -r "$PREFIX" "$STAGING/$NAME"
DEST="$STAGING/$NAME"

for exe in DeepSkyStacker.exe DeepSkyStackerLive.exe DeepSkyStackerCL.exe; do
	[ -f "$DEST/$exe" ] || die "$exe is missing from $PREFIX"
done

# Symbols and the VC++ redistributable installer stay out of the zip.
find "$DEST" \( -name '*.pdb' -o -name '*.ilk' -o -iname 'vc_redist*.exe' \) -delete

# The C++ runtime and OpenMP DLLs go next to the executables, so nothing has
# to be installed first.
redist="${VCToolsRedistDir:-}"
[ -n "$redist" ] || die "VCToolsRedistDir is not set; run from a Visual Studio developer environment (build.ps1 does that)"
redist="$(unix_path "$redist")"
copied=0
for dir in "$redist"/x64/Microsoft.VC*.CRT "$redist"/x64/Microsoft.VC*.OpenMP; do
	[ -d "$dir" ] || continue
	cp "$dir"/*.dll "$DEST/"
	copied=1
done
[ "$copied" = 1 ] || die "no CRT/OpenMP DLLs under $redist/x64"

cat >"$DEST/READ ME FIRST.txt" <<'EOF'
DeepSkyStacker portable build

Unzip the folder anywhere and run DeepSkyStacker.exe, DeepSkyStackerLive.exe
or DeepSkyStackerCL.exe. Nothing needs to be installed.

If Windows blocks the program, right-click the downloaded zip, choose
Properties, tick "Unblock" and unzip it again.
EOF

log "zipping"
rm -f "$OUT/$NAME.zip"
if command -v 7z >/dev/null 2>&1; then
	(cd "$STAGING" && 7z a -tzip -mx=9 "$(native_path "$OUT/$NAME.zip")" "$NAME" >/dev/null)
else
	powershell.exe -NoProfile -Command "Compress-Archive -Path '$(native_path "$DEST")' -DestinationPath '$(native_path "$OUT/$NAME.zip")'"
fi
rm -rf "$STAGING"
