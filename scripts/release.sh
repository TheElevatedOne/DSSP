#!/usr/bin/env bash
# Publishes the packages in DIR as the TAG release of this repository, with
# the same tag, title style and pre-release flag as the upstream DSS release.
#
#   release.sh TAG DIR      (needs gh with GH_TOKEN; GITHUB_REPOSITORY is set in Actions)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

TAG="${1:?usage: release.sh TAG DIR}" DIR="${2:?usage: release.sh TAG DIR}"
REPO="${GITHUB_REPOSITORY:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"

shopt -s nullglob
files=("$DIR"/*)
[ ${#files[@]} -gt 0 ] || die "nothing to publish in $DIR"
(cd "$DIR" && sha256sum -- * >SHA256SUMS.txt)
files=("$DIR"/*)

prerelease=()
upstream_title="DeepSkyStacker $TAG"
if info="$(gh release view "$TAG" -R "$DSS_REPO" --json name,isPrerelease 2>/dev/null)"; then
	[ "$(jq -r .isPrerelease <<<"$info")" = true ] && prerelease=(--prerelease)
	upstream_title="$(jq -r .name <<<"$info")"
fi

# A build started by hand on a branch: create the tag now.
if ! git ls-remote --exit-code --tags origin "refs/tags/$TAG" >/dev/null; then
	"$(dirname "${BASH_SOURCE[0]}")/make-tag.sh" "$TAG" ${prerelease[@]+"${prerelease[@]}"}
fi

notes="$(mktemp)"
cat >"$notes" <<EOF
Portable (no installer) builds of [$upstream_title]($DSS_REPO_URL/releases/tag/$TAG), built from the unmodified upstream sources (the \`DSS\` submodule at this tag) by [DSSP](https://github.com/$REPO).

| Platform | File |
|---|---|
| Linux x86_64 (glibc 2.35+) | \`DeepSkyStacker-$TAG-linux-x86_64.AppImage\`; \`-appdir.tar.gz\` is the same unpacked, \`-usr.tar.gz\` is a \`/usr\` tree |
| macOS 26+ Apple Silicon | \`DeepSkyStacker-$TAG-macos-arm64.zip\` |
| macOS 26+ Intel | \`DeepSkyStacker-$TAG-macos-x86_64.zip\` |
| Windows 10/11 x64 | \`DeepSkyStacker-$TAG-windows-x64.zip\` |

How to run them: [README](https://github.com/$REPO#running-the-portable-builds). What changed in DeepSkyStacker: [upstream release notes]($DSS_REPO_URL/releases/tag/$TAG).
EOF

if gh release view "$TAG" -R "$REPO" >/dev/null 2>&1; then
	log "release $TAG exists, replacing its files"
	gh release upload "$TAG" "${files[@]}" -R "$REPO" --clobber
else
	log "creating release $TAG"
	gh release create "$TAG" "${files[@]}" -R "$REPO" --verify-tag \
		--title "DeepSkyStacker $TAG (portable)" --notes-file "$notes" ${prerelease[@]+"${prerelease[@]}"}
fi
rm -f "$notes"
