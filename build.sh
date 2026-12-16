#!/usr/bin/env bash
# DSSP: build a portable DeepSkyStacker release from the upstream sources.
#
#   ./build.sh [TAG] [options]
#
# Works on Linux, macOS and Windows (Git Bash, see build.ps1). Everything it
# downloads goes into the work directory (default ./work); results go to ./dist.
set -euo pipefail

DSSP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/common.sh
source "$DSSP_DIR/scripts/common.sh"

usage() {
	cat <<EOF
Usage: ./build.sh [TAG] [options]

Builds DeepSkyStacker from the DSS submodule ($DSS_REPO_URL) and packs it
as a portable release for the current platform. With TAG, the submodule is
switched to that DSS tag first; without it, the commit the submodule is at
is built.

Options:
  -s, --src DIR       build this DSS source tree instead of the submodule
  -w, --work DIR      work directory for sources, Qt, vcpkg and build trees
                      (default: $DSSP_DIR/work)
  -o, --out DIR       where the packages go (default: $DSSP_DIR/dist)
  -j, --jobs N        parallel build jobs (default: all cores)
  -c, --container     Linux only: build inside the Ubuntu 22.04 container
                      (docker or podman), the way the releases are built
      --qt DIR        use this Qt installation (the kit dir, e.g. ~/Qt/6.12.1/gcc_64)
                      instead of downloading the version DSS asks for
      --vcpkg DIR     use this vcpkg checkout instead of cloning one
      --no-package    stop after building and installing
      --clean         delete the build tree for TAG before building
  -h, --help          show this help

Environment: QTDIR and VCPKG_ROOT are honoured like --qt and --vcpkg.
EOF
}

TAG=""
SRC=""
WORK="$DSSP_DIR/work"
OUT="$DSSP_DIR/dist"
JOBS=""
CONTAINER=0
PACKAGE=1
CLEAN=0
QT_KIT="${QTDIR:-}"
VCPKG="${VCPKG_ROOT:-}"

while [ $# -gt 0 ]; do
	case "$1" in
		-s|--src) SRC="$2"; shift 2 ;;
		-w|--work) WORK="$2"; shift 2 ;;
		-o|--out) OUT="$2"; shift 2 ;;
		-j|--jobs) JOBS="$2"; shift 2 ;;
		-c|--container) CONTAINER=1; shift ;;
		--qt) QT_KIT="$2"; shift 2 ;;
		--vcpkg) VCPKG="$2"; shift 2 ;;
		--no-package) PACKAGE=0; shift ;;
		--clean) CLEAN=1; shift ;;
		-h|--help) usage; exit 0 ;;
		-*) die "unknown option: $1 (see --help)" ;;
		*) [ -z "$TAG" ] || die "only one TAG can be given"; TAG="$1"; shift ;;
	esac
done

OS="$(detect_os)"
[ -n "$JOBS" ] || JOBS="$(cpu_count)"

[ "$CONTAINER" = 0 ] || [ "$OS" = linux ] || die "--container only works on Linux"

mkdir -p "$WORK" "$OUT"
WORK="$(cd "$WORK" && pwd)"
OUT="$(cd "$OUT" && pwd)"

# --- 1. sources ---------------------------------------------------------------
if [ -n "$SRC" ]; then
	SRC="$(cd "$SRC" && pwd)"
	[ -n "$TAG" ] || TAG="$(git -C "$SRC" describe --tags --exact-match 2>/dev/null || echo local)"
else
	# The submodule stays clean: the build uses an exported copy of it.
	TAG="$(checkout_submodule "$DSSP_DIR" "$TAG")"
	SRC="$WORK/src/$TAG"
	export_submodule "$DSSP_DIR" "$SRC"
fi
log "DeepSkyStacker $TAG ($OS, $(host_arch)) from $SRC"

if [ "$CONTAINER" = 1 ]; then
	pass=(--work "$WORK" --out "$OUT" --src "$SRC" --jobs "$JOBS")
	[ "$PACKAGE" = 1 ] || pass+=(--no-package)
	[ "$CLEAN" = 0 ] || pass+=(--clean)
	exec "$DSSP_DIR/scripts/linux/container.sh" "$TAG" "${pass[@]}"
fi

"$DSSP_DIR/scripts/patch-source.sh" "$SRC"

# --- 2. tools -----------------------------------------------------------------
setup_python_tools "$WORK/tools"

QT_VERSION="$(dss_qt_version "$SRC")"
[ -n "$QT_VERSION" ] || die "could not read the Qt version from $SRC/CMakeLists.txt"
if [ -z "$QT_KIT" ]; then
	QT_KIT="$(install_qt "$QT_VERSION" "$WORK/qt" "$OS")"
fi
[ -d "$QT_KIT/lib/cmake/Qt6" ] || die "no Qt 6 kit in $QT_KIT"
log "Qt $QT_VERSION: $QT_KIT"

if [ -z "$VCPKG" ]; then
	VCPKG="$WORK/vcpkg"
	setup_vcpkg "$VCPKG" "$SRC/vcpkg.json"
fi
log "vcpkg: $VCPKG"
prefetch_vcpkg_downloads "$VCPKG"

if [ "$OS" = macos ]; then
	OMP_ROOT="$(setup_openmp_macos)"
	log "OpenMP: $OMP_ROOT"
fi

# --- 3. configure, build, install --------------------------------------------
BUILD="$WORK/build/$TAG-$OS-$(host_arch)"
STAGE="$WORK/stage/$TAG-$OS-$(host_arch)"
if [ "$CLEAN" = 1 ]; then rm -rf "$BUILD" "$STAGE"; fi
mkdir -p "$BUILD" "$STAGE"

export QTDIR="$(native_path "$QT_KIT")"
export VCPKG_ROOT="$(native_path "$VCPKG")"
export VCPKG_KEEP_ENV_VARS="QTDIR"
export VCPKG_DISABLE_METRICS=1
# Built packages are cached here, so rebuilding or building another tag
# does not compile every dependency again.
[ -n "${VCPKG_DEFAULT_BINARY_CACHE:-}" ] || VCPKG_DEFAULT_BINARY_CACHE="$WORK/vcpkg-cache"
mkdir -p "$(unix_path "$VCPKG_DEFAULT_BINARY_CACHE")"
export VCPKG_DEFAULT_BINARY_CACHE="$(native_path "$(unix_path "$VCPKG_DEFAULT_BINARY_CACHE")")"
export DSSP_STAGE="$(native_path "$STAGE")"
export CMAKE_BUILD_PARALLEL_LEVEL="$JOBS"
export VCPKG_MAX_CONCURRENCY="$JOBS"

cmake_args=(
	-S "$(native_path "$SRC")"
	-B "$(native_path "$BUILD")"
	-G Ninja
	-DCMAKE_BUILD_TYPE=RelWithDebInfo
	-DCMAKE_PREFIX_PATH="$QTDIR"
)
case "$OS" in
	linux)
		# Static libstdc++/libgcc: the binaries then run on any distro with
		# glibc >= the build host's, without the GLIBCXX_3.4.xx errors.
		cmake_args+=(-DCMAKE_EXE_LINKER_FLAGS="-static-libstdc++ -static-libgcc")
		;;
	macos)
		arch="$(host_arch)"
		omp_flags="-Xclang -fopenmp -I$OMP_ROOT/include"
		cmake_args+=(
			-DCMAKE_OSX_ARCHITECTURES="$arch"
			-DOpenMP_C_FLAGS="$omp_flags" -DOpenMP_CXX_FLAGS="$omp_flags"
			-DOpenMP_C_LIB_NAMES=omp -DOpenMP_CXX_LIB_NAMES=omp
			-DOpenMP_omp_LIBRARY="$OMP_ROOT/lib/libomp.dylib"
		)
		;;
esac

log "configuring (this also builds the vcpkg dependencies, which takes a while)"
cmake "${cmake_args[@]}"

log "building with $JOBS jobs"
cmake --build "$(native_path "$BUILD")" --parallel "$JOBS"

PREFIX="$(sed -n 's/^CMAKE_INSTALL_PREFIX:[A-Z]*=//p' "$BUILD/CMakeCache.txt")"
[ -n "$PREFIX" ] || die "no CMAKE_INSTALL_PREFIX in the CMake cache"
PREFIX="$(unix_path "$PREFIX")"
log "installing to $PREFIX"
# DSS hands relative paths (--dir .) to windeployqt, so run from the prefix.
mkdir -p "$PREFIX"
(cd "$PREFIX" && cmake --install "$(native_path "$BUILD")")

if [ "$PACKAGE" = 0 ]; then
	log "done, installed tree: $PREFIX"
	exit 0
fi

# --- 4. package ---------------------------------------------------------------
NAME="DeepSkyStacker-$TAG-$OS-$(dist_arch)"
case "$OS" in
	linux) "$DSSP_DIR/scripts/linux/package.sh" "$PREFIX" "$SRC" "$QT_KIT" "$WORK/tools" "$OUT" "$NAME" ;;
	macos) "$DSSP_DIR/scripts/macos/package.sh" "$PREFIX" "$BUILD" "$OUT" "$NAME" ;;
	windows) "$DSSP_DIR/scripts/windows/package.sh" "$PREFIX" "$OUT" "$NAME" ;;
esac
log "done:"
ls -l "$OUT" | grep -F "$NAME" || true
