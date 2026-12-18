#!/usr/bin/env bash
# Creates tag TAG in this repository on a commit whose DSS submodule is at the
# DSS tag of the same name (and whose deps/ submodules are at the commits that
# tag pins), and pushes it.
#
#   make-tag.sh TAG [--prerelease]
#
# The commit goes onto the current branch (and is pushed) when TAG is a final
# release at least as new as the one the branch has. Pre-releases and older
# tags get a commit outside the branch that only the tag points to.
set -euo pipefail
DSSP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$DSSP_DIR/scripts/common.sh"

TAG="${1:?usage: make-tag.sh TAG [--prerelease]}"
PRERELEASE=0
[ "${2:-}" = --prerelease ] && PRERELEASE=1
cd "$DSSP_DIR"

if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
	log "tag $TAG exists already"
	exit 0
fi
[ -z "$(git status --porcelain --ignore-submodules=all)" ] || die "the working tree has changes"

git config user.name >/dev/null || git config user.name "github-actions[bot]"
git config user.email >/dev/null || git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

branch="$(git symbolic-ref --short -q HEAD || true)"
checkout_submodule "$DSSP_DIR" "" >/dev/null
# The DSS tag the branch is at (shallow clones have no tags locally).
current="$(git -C DSS ls-remote --tags origin | awk -v c="$(git -C DSS rev-parse HEAD)" \
	'$1 == c { t = $2; sub("refs/tags/", "", t); sub(/\^\{\}$/, "", t); print t; exit }')"

version() { sed -E 's/^([0-9.]+).*/\1/' <<<"$1"; }
newer_or_same() { # A B: A >= B
	[ "$(printf '%s\n%s\n' "$(version "$1")" "$(version "$2")" | sort -V | head -n1)" = "$(version "$2")" ]
}

on_branch=0
if [ -n "$branch" ] && [ "$PRERELEASE" = 0 ] && { [ -z "$current" ] || newer_or_same "$TAG" "$current"; }; then
	on_branch=1
fi

checkout_submodule "$DSSP_DIR" "$TAG" >/dev/null
git add DSS
# SmtpClient-for-Qt and skyshot-solver follow the commits this DSS tag pins.
sync_dep_submodules "$DSSP_DIR"
if [ "$on_branch" = 0 ]; then
	git checkout --quiet --detach
fi
if ! git diff --cached --quiet; then
	git commit --quiet -m "DSS $TAG"
fi
git tag "$TAG"

if [ "$on_branch" = 1 ]; then
	log "tagging $TAG on $branch"
	git push --quiet origin "$branch" "refs/tags/$TAG"
else
	log "tagging $TAG outside $branch"
	git push --quiet origin "refs/tags/$TAG"
	git checkout --quiet "${branch:-HEAD}"
	git submodule update --quiet
fi
