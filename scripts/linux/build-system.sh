#!/usr/bin/env bash
# Linux: builds DeepSkyStacker against the system's Qt and libraries, the way
# a distribution package wants it. No vcpkg, no bundled Qt and no downloads:
# everything comes from this repository's submodules and the installed
# development packages.
#
#   build-system.sh [build|install|all] [options]
#
# "build" compiles, "install" copies the result into DESTDIR/PREFIX, "all"
# (the default) does both.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DSSP_DIR="$(cd "$HERE/../.." && pwd)"
source "$HERE/../common.sh"
source "$HERE/layout.sh"

usage() {
	cat <<EOF
Usage: scripts/linux/build-system.sh [build|install|all] [options]

Options:
      --src DIR         DSS sources; they are patched in place
                        (default: a copy of the DSS submodule in BUILD/src)
      --smtpmime DIR    SmtpClient-for-Qt sources (default: deps/SmtpClient-for-Qt)
      --skyshot DIR     skyshot-solver sources (default: deps/skyshot-solver)
  -b, --build DIR       build directory (default: $DSSP_DIR/work/system)
      --prefix DIR      install prefix (default: /usr)
      --destdir DIR     staging root for "install" (default: none, i.e. /)
      --qt DIR          Qt 6 prefix (default: /usr when it has Qt 6, else CMake's search)
      --build-type T    CMAKE_BUILD_TYPE (default: RelWithDebInfo, the one upstream
                        releases; its Release adds LTO, which fails to link)
  -j, --jobs N          parallel build jobs (default: all cores)
  -h, --help            show this help

Needs: cmake, ninja, pkg-config, a C++23 compiler, and the development files
of Qt 6 (base, svg, tools), boost, cfitsio, curl, exiv2, expat, libraw,
libtiff, zlib and OpenMP.
EOF
}

ACTION=all
SRC="" SMTP="$DSSP_DIR/deps/SmtpClient-for-Qt" SKYSHOT="$DSSP_DIR/deps/skyshot-solver"
BUILD="$DSSP_DIR/work/system" PREFIX=/usr DESTDIR_="" QT="" TYPE=RelWithDebInfo JOBS=""
while [ $# -gt 0 ]; do
	case "$1" in
		build|install|all) ACTION="$1"; shift ;;
		--src) SRC="$2"; shift 2 ;;
		--smtpmime) SMTP="$2"; shift 2 ;;
		--skyshot) SKYSHOT="$2"; shift 2 ;;
		-b|--build) BUILD="$2"; shift 2 ;;
		--prefix) PREFIX="$2"; shift 2 ;;
		--destdir) DESTDIR_="$2"; shift 2 ;;
		--qt) QT="$2"; shift 2 ;;
		--build-type) TYPE="$2"; shift 2 ;;
		-j|--jobs) JOBS="$2"; shift 2 ;;
		-h|--help) usage; exit 0 ;;
		*) die "unknown argument: $1 (see --help)" ;;
	esac
done
[ "$(detect_os)" = linux ] || die "build-system.sh is for Linux"
[ -n "$JOBS" ] || JOBS="$(cpu_count)"
mkdir -p "$BUILD"
BUILD="$(cd "$BUILD" && pwd)"
DEPS="$BUILD/deps" SHIMS="$BUILD/shims"

if [ -z "$SRC" ]; then
	checkout_submodule "$DSSP_DIR" "" >/dev/null
	SRC="$BUILD/src"
	export_submodule "$DSSP_DIR" "$SRC"
fi
SRC="$(cd "$SRC" && pwd)"
[ -f "$SRC/CMakeLists.txt" ] || die "no DSS sources in $SRC"

# REF of a vcpkg overlay port: the commit DSS itself builds that dependency from.
port_ref() { # PORT
	sed -n 's/^[[:space:]]*REF[[:space:]]\{1,\}\([0-9a-f]\{40\}\).*/\1/p' \
		"$SRC/vcpkg_overlay_ports/$1/portfile.cmake" 2>/dev/null | head -n1
}

check_dep() { # NAME DIR PORT FILE
	local name="$1" dir="$2" want have
	[ -f "$dir/$4" ] || die "$name sources not found in $dir (run: git submodule update --init)"
	want="$(port_ref "$3")"
	have="$(git -C "$dir" rev-parse HEAD 2>/dev/null || true)"
	if [ -n "$want" ] && [ -n "$have" ] && [ "$want" != "$have" ]; then
		warn "$name is at ${have:0:10}, DSS expects ${want:0:10}"
	fi
}

do_build() {
	check_dep SmtpClient-for-Qt "$SMTP" smtpmime CMakeLists.txt
	check_dep skyshot-solver "$SKYSHOT" skyshot-solver cpp/CMakeLists.txt

	"$DSSP_DIR/scripts/patch-source.sh" "$SRC"
	# DSS replaces CMAKE_CXX_FLAGS; keep the caller's CXXFLAGS (and leave -g to
	# them). And no -Werror: compilers newer than upstream's warn about more.
	local tmp f
	tmp="$(mktemp)"
	while IFS= read -r f; do
		sed -e 's|set(CMAKE_CXX_FLAGS "-g -Wno-ignored-attributes|set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -Wno-ignored-attributes|' \
			-e 's|-Wno-empty-body -Werror -fopenmp|-Wno-empty-body -fopenmp|' "$f" >"$tmp" && cat "$tmp" >"$f"
	done < <(find "$SRC" -maxdepth 2 -name CMakeLists.txt)
	rm -f "$tmp"

	local qt_args=()
	[ -n "$QT" ] || { [ -f /usr/lib/cmake/Qt6/Qt6Config.cmake ] && QT=/usr; }
	if [ -n "$QT" ]; then
		[ -f "$QT/lib/cmake/Qt6/Qt6Config.cmake" ] || die "no Qt 6 in $QT"
		# Pinned, so that a Qt somewhere on PATH cannot be picked up instead.
		qt_args=(-DQT_DIR="$QT/lib/cmake/Qt6" -DQt6_DIR="$QT/lib/cmake/Qt6")
	fi
	local common=(-G Ninja -DCMAKE_BUILD_TYPE="$TYPE" -Wno-dev ${qt_args[@]+"${qt_args[@]}"})

	# --- the two dependencies distributions do not package, as static libraries
	log "building SmtpClient-for-Qt"
	cmake -S "$SMTP" -B "$BUILD/smtpmime" "${common[@]}" -DCMAKE_INSTALL_PREFIX="$DEPS" \
		-DCMAKE_INSTALL_LIBDIR=lib -DBUILD_SHARED_LIBS=OFF -DBUILD_DEMOS=OFF -DBUILD_TESTS=OFF \
		-DCMAKE_POSITION_INDEPENDENT_CODE=ON
	cmake --build "$BUILD/smtpmime" --parallel "$JOBS"
	cmake --install "$BUILD/smtpmime" >/dev/null

	log "building skyshot-solver"
	cmake -S "$SKYSHOT/cpp" -B "$BUILD/skyshot" "${common[@]}" -DCMAKE_INSTALL_PREFIX="$DEPS" \
		-DCMAKE_INSTALL_LIBDIR=lib -DBUILD_SHARED_LIBS=OFF -DSKYSHOT_BUILD_CLI=OFF \
		-DSKYSHOT_BUILD_TESTS=OFF -DSKYSHOT_BUILD_EXAMPLES=OFF -DSKYSHOT_INSTALL=ON \
		-DCMAKE_POSITION_INDEPENDENT_CODE=ON
	cmake --build "$BUILD/skyshot" --parallel "$JOBS"
	cmake --install "$BUILD/skyshot" >/dev/null

	# --- stand-ins for what vcpkg would provide
	# DSS always loads $VCPKG_ROOT/scripts/buildsystems/vcpkg.cmake: an empty one.
	mkdir -p "$SHIMS/vcpkg/scripts/buildsystems" "$SHIMS/libraw" "$SHIMS/boost_align" "$SHIMS/boost_interprocess"
	: >"$SHIMS/vcpkg/scripts/buildsystems/vcpkg.cmake"
	# Distribution libraw has pkg-config files but no CMake package.
	cat >"$SHIMS/libraw/libraw-config.cmake" <<'EOF'
find_package(PkgConfig REQUIRED)
pkg_check_modules(DSSP_LIBRAW_R REQUIRED IMPORTED_TARGET GLOBAL libraw_r)
if(NOT TARGET libraw::raw_r)
	add_library(libraw::raw_r INTERFACE IMPORTED GLOBAL)
	target_link_libraries(libraw::raw_r INTERFACE PkgConfig::DSSP_LIBRAW_R)
endif()
EOF
	# Header-only Boost libraries often come without their own CMake package.
	local lib
	for lib in align interprocess; do
		cat >"$SHIMS/boost_$lib/boost_$lib-config.cmake" <<EOF
find_package(Boost REQUIRED)
if(NOT TARGET Boost::$lib)
	add_library(Boost::$lib INTERFACE IMPORTED GLOBAL)
	target_link_libraries(Boost::$lib INTERFACE Boost::headers)
endif()
EOF
	done

	# --- DeepSkyStacker
	log "configuring DeepSkyStacker"
	export VCPKG_ROOT="$SHIMS/vcpkg" DSSP_STAGE="$BUILD/stage"
	mkdir -p "$DSSP_STAGE"
	cmake -S "$SRC" -B "$BUILD/dss" "${common[@]}" -DCMAKE_PREFIX_PATH="$DEPS;$SHIMS" -DCMAKE_SKIP_RPATH=ON
	log "building DeepSkyStacker with $JOBS jobs"
	cmake --build "$BUILD/dss" --parallel "$JOBS"
}

do_install() {
	local usr="$DESTDIR_$PREFIX" app
	local bin="$usr/lib/deepskystacker/bin"
	for app in "${LINUX_APPS[@]}"; do
		[ -x "$BUILD/dss/$app/$app" ] || die "$app is not built yet (run the build step first)"
	done
	log "installing to $usr"
	mkdir -p "$bin"
	for app in "${LINUX_APPS[@]}"; do
		install -m755 "$BUILD/dss/$app/$app" "$bin/$app"
	done
	install_help "$SRC" "$bin"
	install_share "$SRC" "$DSSP_DIR" "$usr/share"
	finish_usr_tree "$usr"
}

case "$ACTION" in
	build) do_build ;;
	install) do_install ;;
	all) do_build; do_install ;;
esac
log "done"
