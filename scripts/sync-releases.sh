#!/usr/bin/env bash
# Tags and starts build.yml for every upstream DSS release (MIN_TAG or newer)
# that has no release here. A tag whose latest build failed is not retried (start it
# again by hand once the cause is fixed), and pre-releases are skipped once
# their final release is out.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# Oldest release this build system targets; older ones can be built by hand.
MIN_TAG="${MIN_TAG:-6.3.0}"
REPO="${GITHUB_REPOSITORY:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"

# Numeric part of a tag (6.3.0-Beta2 -> 6.3.0) for the MIN_TAG comparison.
version_ge() { # A B: A >= B
	local a b
	a="$(sed -E 's/^([0-9.]+).*/\1/' <<<"$1")" b="$(sed -E 's/^([0-9.]+).*/\1/' <<<"$2")"
	[ "$(printf '%s\n%s\n' "$a" "$b" | sort -V | head -n1)" = "$b" ]
}

mapfile -t upstream < <(gh release list -R "$DSS_REPO" --limit 50 --exclude-drafts --json tagName -q '.[].tagName')
mapfile -t upstream_pre < <(gh release list -R "$DSS_REPO" --limit 50 --exclude-drafts --json tagName,isPrerelease -q '.[] | select(.isPrerelease) | .tagName')
mapfile -t ours < <(gh release list -R "$REPO" --limit 200 --json tagName -q '.[].tagName')
# Newest first: "<title>\t<status>\t<conclusion>"
mapfile -t runs < <(gh run list -R "$REPO" --workflow build.yml --limit 200 \
	--json displayTitle,status,conclusion -q '.[] | [.displayTitle, .status, .conclusion] | @tsv')

started=0
for tag in "${upstream[@]}"; do
	version_ge "$tag" "$MIN_TAG" || continue
	printf '%s\n' "${ours[@]}" | grep -qxF -- "$tag" && continue
	if [ "${tag%%-*}" != "$tag" ] && printf '%s\n' "${upstream[@]}" | grep -qxF -- "${tag%%-*}"; then
		continue
	fi
	last="$(printf '%s\n' "${runs[@]}" | awk -F '\t' -v t="Build $tag" '$1 == t { print $2 "/" $3; exit }')"
	case "$last" in
		completed/success | "") ;;
		completed/*) log "$tag: the last build ended with ${last#*/}, not retrying"; continue ;;
		*) log "$tag: a build is ${last%%/*}"; continue ;;
	esac
	log "$tag: starting a build"
	if [ -n "${DRY_RUN:-}" ]; then log "(dry run)"; else
		pre=()
		printf '%s\n' "${upstream_pre[@]}" | grep -qxF -- "$tag" && pre=(--prerelease)
		"$(dirname "${BASH_SOURCE[0]}")/make-tag.sh" "$tag" ${pre[@]+"${pre[@]}"}
		gh workflow run build.yml -R "$REPO" --ref "$tag" -f tag="$tag" -f release=true
	fi
	started=$((started + 1))
done
log "started $started build(s)"
