#!/usr/bin/env bash
# Runs build.sh inside the Ubuntu 22.04 build container (docker or podman).
# build.sh --container calls it with TAG, --src DIR and the other options.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DSSP_DIR="$(cd "$HERE/../.." && pwd)"
source "$HERE/../common.sh"

IMAGE="${DSSP_IMAGE:-dssp-linux-build:22.04}"
ENGINE="${DSSP_ENGINE:-}"
if [ -z "$ENGINE" ]; then
	if command -v podman >/dev/null 2>&1; then ENGINE=podman
	elif command -v docker >/dev/null 2>&1; then ENGINE=docker
	else die "neither podman nor docker is installed"; fi
fi

args=()
work="$DSSP_DIR/work" out="$DSSP_DIR/dist" src=""
while [ $# -gt 0 ]; do
	case "$1" in
		-c|--container) shift ;;
		-w|--work) work="$2"; shift 2 ;;
		-o|--out) out="$2"; shift 2 ;;
		-s|--src) src="$2"; shift 2 ;;
		--qt|--vcpkg) die "$1 is not supported with --container (the container downloads its own)" ;;
		*) args+=("$1"); shift ;;
	esac
done
mkdir -p "$work" "$out"
work="$(cd "$work" && pwd)" out="$(cd "$out" && pwd)"

log "building the $IMAGE image with $ENGINE"
# Launchpad (the GCC PPA) times out now and then, so retry.
for try in 1 2 3; do
	"$ENGINE" build -t "$IMAGE" -f "$HERE/Dockerfile" "$HERE" >&2 && break
	[ "$try" = 3 ] && die "building the container image failed"
	warn "building the container image failed (attempt $try), retrying"
	sleep 30
done

mounts=(-v "$DSSP_DIR:/dssp:ro" -v "$work:/work" -v "$out:/out")
inner=(/dssp/build.sh --work /work --out /out)
if [ -n "$src" ]; then
	src="$(cd "$src" && pwd)"
	case "$src" in
		"$work"/*) inner+=(--src "/work/${src#"$work"/}") ;; # stable path for the CMake cache
		*) mounts+=(-v "$src:/src"); inner+=(--src /src) ;;
	esac
fi
user=()
# Rootless podman maps the host user to root already; docker needs --user.
[ "$ENGINE" = docker ] && user=(--user "$(id -u):$(id -g)" -e HOME=/work/home)
mkdir -p "$work/home"

log "running build.sh in the container"
exec "$ENGINE" run --rm -w /work "${mounts[@]}" "${user[@]}" \
	"$IMAGE" "${inner[@]}" ${args[@]+"${args[@]}"}
