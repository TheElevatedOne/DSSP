#!/usr/bin/env bash
# Small, idempotent changes to the DSS sources so they build anywhere:
#  - files DSS copies to ~/build go to $DSSP_STAGE instead
#  - no Developer ID signing, notarisation timestamp or keychain unlock on macOS
#    (those need David Partridge's certificate; the bundles get ad-hoc signed)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

SRC="${1:?usage: patch-source.sh DSS_SOURCE_DIR}"
sedi() { # FILE SED_ARGS...: portable in-place sed (macOS has BSD sed and bash 3.2)
	local f="$1" tmp
	shift
	tmp="$(mktemp)"
	sed "$@" "$f" >"$tmp" && cat "$tmp" >"$f"
	rm -f "$tmp"
}

changed=0
while IFS= read -r f; do
	before="$(cksum <"$f")"
	sedi "$f" -e 's#\$ENV{HOME}/build#$ENV{DSSP_STAGE}#g' \
		-e '/-codesign=/d' \
		-e '/\.unlock_keychain/d' \
		-e 's/ -hardened-runtime//g' \
		-e 's/ -timestamp//g'
	[ "$before" = "$(cksum <"$f")" ] || { changed=$((changed + 1)); log "patched ${f#"$SRC"/}"; }
done < <(find "$SRC" -name CMakeLists.txt -not -path '*/build/*' -not -path '*/vcpkg_installed/*')

# Upstream can move things around; say so when a change no longer applies.
if grep -rqs --include=CMakeLists.txt 'ENV{HOME}/build' "$SRC"; then
	warn "some CMakeLists.txt still write to \$HOME/build"
fi
grep -q 'DSSP_STAGE' "$SRC/CMakeLists.txt" ||
	warn "CMakeLists.txt no longer sets CMAKE_INSTALL_PREFIX from \$HOME/build; the install prefix is read from the CMake cache anyway"
[ "$changed" -gt 0 ] || log "sources already patched"
