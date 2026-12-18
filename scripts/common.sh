# shellcheck shell=bash
# Helpers shared by build.sh and the packaging scripts.

DSS_REPO="deepskystacker/DSS"
DSS_REPO_URL="https://github.com/$DSS_REPO"
# aqtinstall 3.3.0 cannot install Qt 6.12.1+ yet; this master commit can.
AQT_SPEC="aqtinstall @ git+https://github.com/miurahr/aqtinstall@4c759852b1108cc801d8e24979136b895b5155d4"
QT_MIRRORS="https://qt.mirror.constant.com https://mirrors.ocf.berkeley.edu/qt https://ftp.fau.de/qtproject https://download.qt.io"
OPENMP_MAC_URL="https://mac.r-project.org/openmp/openmp-19.1.5-darwin20-Release.tar.gz"

log() { printf '\033[1;34m==>\033[0m %s\n' "$*" >&2; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

detect_os() {
	case "$(uname -s)" in
		Linux) echo linux ;;
		Darwin) echo macos ;;
		MINGW*|MSYS*|CYGWIN*) echo windows ;;
		*) die "unsupported system: $(uname -s)" ;;
	esac
}

host_arch() {
	case "$(uname -m)" in
		x86_64|amd64|AMD64) echo x86_64 ;;
		arm64|aarch64) echo arm64 ;;
		*) uname -m ;;
	esac
}

# Architecture name used in the package file names.
dist_arch() {
	if [ "$(detect_os)" = windows ]; then echo x64; else host_arch; fi
}

cpu_count() {
	nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo "${NUMBER_OF_PROCESSORS:-4}"
}

# Path for native (non-MSYS) programs: C:/x/y on Windows, unchanged elsewhere.
native_path() {
	if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s\n' "$1"; fi
}
unix_path() {
	if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; else printf '%s\n' "$1"; fi
}

# Puts the DSS submodule of DSSP_DIR on TAG (fetching it if needed) and prints
# the tag it is on. Without TAG it stays where it is.
checkout_submodule() { # DSSP_DIR [TAG]
	local root="$1" tag="${2:-}" sub
	sub="$root/DSS"
	if [ ! -e "$sub/.git" ]; then
		log "initialising the DSS submodule"
		git -C "$root" submodule update --init --depth 1 DSS >&2
	fi
	if [ -n "$tag" ]; then
		if [ "$(git -C "$sub" describe --tags --exact-match 2>/dev/null)" != "$tag" ]; then
			if ! git -C "$sub" rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
				log "fetching DSS $tag"
				git -C "$sub" fetch --quiet --depth 1 origin tag "$tag" >&2 || die "DSS has no tag $tag"
			fi
			[ -z "$(git -C "$sub" status --porcelain)" ] || die "the DSS submodule has local changes; commit or discard them first"
			log "switching the DSS submodule to $tag"
			git -C "$sub" -c advice.detachedHead=false checkout --quiet "$tag" >&2
		fi
	else
		tag="$(git -C "$sub" describe --tags --exact-match 2>/dev/null || git -C "$sub" rev-parse --short HEAD)"
	fi
	printf '%s\n' "$tag"
}

# The dependencies DSS builds from its own vcpkg overlay ports and that
# distributions do not package: "port submodule-path".
DEP_SUBMODULES="smtpmime:deps/SmtpClient-for-Qt skyshot-solver:deps/skyshot-solver"

# Moves the deps/ submodules to the repository and commit that the DSS
# submodule's overlay ports name, and stages the result.
sync_dep_submodules() { # DSSP_DIR
	local root="$1" spec port dir portfile repo ref url
	for spec in $DEP_SUBMODULES; do
		port="${spec%%:*}" dir="${spec#*:}"
		portfile="$root/DSS/vcpkg_overlay_ports/$port/portfile.cmake"
		[ -f "$portfile" ] || { warn "DSS has no $port overlay port any more"; continue; }
		repo="$(sed -n 's/^[[:space:]]*REPO[[:space:]]\{1,\}\([^[:space:]]*\).*/\1/p' "$portfile" | head -n1)"
		ref="$(sed -n 's/^[[:space:]]*REF[[:space:]]\{1,\}\([0-9a-f]\{40\}\).*/\1/p' "$portfile" | head -n1)"
		[ -n "$repo" ] && [ -n "$ref" ] || { warn "could not read REPO/REF from $portfile"; continue; }
		url="https://github.com/$repo.git"
		if [ "$(git -C "$root" config -f .gitmodules "submodule.$dir.url")" != "$url" ]; then
			log "$dir now comes from $url"
			git -C "$root" config -f .gitmodules "submodule.$dir.url" "$url"
			git -C "$root" submodule --quiet sync "$dir"
		fi
		[ -e "$root/$dir/.git" ] || git -C "$root" submodule update --init --depth 1 "$dir" >&2
		if [ "$(git -C "$root/$dir" rev-parse HEAD)" != "$ref" ]; then
			log "moving $dir to ${ref:0:10}"
			git -C "$root/$dir" fetch --quiet --depth 1 origin "$ref" >&2
			git -C "$root/$dir" -c advice.detachedHead=false checkout --quiet "$ref" >&2
		fi
		git -C "$root" add .gitmodules "$dir"
	done
}

# Copies the submodule's checked-out tree to DIR, unless DIR already holds
# that commit (so rebuilding the same tag is incremental).
export_submodule() { # DSSP_DIR DIR
	local sub="$1/DSS" dir="$2" commit
	commit="$(git -C "$sub" rev-parse HEAD)"
	if [ -f "$dir/.dssp-commit" ] && [ "$(cat "$dir/.dssp-commit")" = "$commit" ]; then
		return
	fi
	log "exporting DSS $(git -C "$sub" rev-parse --short HEAD) to $dir"
	rm -rf "$dir"
	mkdir -p "$dir"
	git -C "$sub" archive --format=tar HEAD | tar -xf - -C "$dir"
	printf '%s\n' "$commit" >"$dir/.dssp-commit"
}

# The Qt version DSS asks for in its top-level find_package(Qt6 x.y.z ...).
dss_qt_version() { # SRC
	grep -E '^[[:space:]]*find_package\(Qt6[[:space:]]+[0-9]+\.[0-9]+(\.[0-9]+)?' "$1/CMakeLists.txt" |
		head -n1 | sed -E 's/.*Qt6[[:space:]]+([0-9.]+).*/\1/'
}

# Python venv with aqtinstall, cmake and ninja; puts its bin dir on PATH.
setup_python_tools() { # DIR
	local dir="$1" py bin
	if [ "$(detect_os)" = windows ]; then bin="$dir/venv/Scripts"; else bin="$dir/venv/bin"; fi
	if [ ! -x "$bin/aqt" ] && [ ! -x "$bin/aqt.exe" ]; then
		py="$(command -v python3 || command -v python || true)"
		[ "$(detect_os)" = windows ] && py="$(command -v python || command -v python3 || true)"
		[ -n "$py" ] || die "Python 3 is needed (for aqtinstall, cmake and ninja)"
		log "creating the tool venv in $dir/venv"
		mkdir -p "$dir"
		"$py" -m venv "$dir/venv"
		"$bin/python" -m pip install --quiet --upgrade pip
		"$bin/python" -m pip install --quiet "$AQT_SPEC" cmake ninja
	fi
	export PATH="$bin:$PATH"
}

# Installs Qt VERSION with aqt below DIR and prints the kit directory.
install_qt() { # VERSION DIR OS
	local version="$1" dir="$2" os="$3" host arch kit
	local modules=(qtimageformats)
	case "$os" in
		linux)
			host=linux; arch=linux_gcc_64; kit=gcc_64
			[ "$(host_arch)" = arm64 ] && { host=linux_arm64; arch=linux_gcc_arm64; kit=gcc_arm64; }
			;;
		macos)
			host=mac; arch=clang_64; kit=macos
			# uChmViewer, the help viewer bundled on macOS, needs Qt WebEngine and Core5Compat.
			modules+=(qtwebengine qtwebchannel qtpositioning qt5compat)
			;;
		windows) host=windows; arch=win64_msvc2022_64; kit=msvc2022_64 ;;
	esac
	if [ ! -d "$dir/$version/$kit/lib/cmake/Qt6" ] || [ ! -f "$dir/$version/$kit/.dssp-complete" ]; then
		log "downloading Qt $version ($arch: ${modules[*]})"
		# download.qt.io redirects to a nearby mirror, and some of those answer
		# aqt with "403 Forbidden", so fixed mirrors go first.
		local mirror ok=0
		mkdir -p "$dir"
		for mirror in ${DSSP_QT_MIRROR:-} $QT_MIRRORS; do
			log "Qt mirror: $mirror"
			if (cd "$dir" && aqt install-qt "$host" desktop "$version" "$arch" -b "$mirror" \
				-O "$(native_path "$dir")" -m "${modules[@]}" >&2); then
				ok=1
				break
			fi
			warn "Qt download from $mirror failed"
		done
		[ "$ok" = 1 ] || die "aqt could not install Qt $version from any mirror"
		touch "$dir/$version/$kit/.dssp-complete"
	fi
	printf '%s\n' "$dir/$version/$kit"
}

# Clones vcpkg (with history: DSS pins a builtin-baseline) and bootstraps it.
setup_vcpkg() { # DIR VCPKG_JSON
	local dir="$1" manifest="$2" baseline
	baseline="$(sed -n 's/.*"builtin-baseline": *"\([0-9a-f]*\)".*/\1/p' "$manifest" | head -n1)"
	if [ ! -d "$dir/.git" ]; then
		log "cloning vcpkg"
		git clone --quiet https://github.com/microsoft/vcpkg.git "$dir"
	elif [ -n "$baseline" ] && ! git -C "$dir" cat-file -e "$baseline^{commit}" 2>/dev/null; then
		log "updating vcpkg (baseline $baseline is missing)"
		git -C "$dir" fetch --quiet origin
		git -C "$dir" merge --quiet --ff-only origin/master || true
	fi
	if [ ! -x "$dir/vcpkg" ] && [ ! -x "$dir/vcpkg.exe" ]; then
		log "bootstrapping vcpkg"
		if [ "$(detect_os)" = windows ]; then
			(cd "$dir" && cmd //c bootstrap-vcpkg.bat -disableMetrics)
		else
			"$dir/bootstrap-vcpkg.sh" -disableMetrics
		fi
	fi
}

# Sources whose original download location is gone, as
# "file sha512 url": vcpkg takes a file from its downloads folder when the
# hash matches, so these are fetched from an archive first.
DEAD_DISTFILES="
chmlib-0.40.zip ad3b0d49fcf99e724c0c38b9c842bae9508d0e4ad47122b0f489c113160f5344223d311abb79f25cbb0b662bb00e2925d338d60dd20a0c309bda2822cda4cd24 https://web.archive.org/web/2019id_/http://www.jedrea.com/chmlib/chmlib-0.40.zip
"

sha512_of() {
	if command -v sha512sum >/dev/null 2>&1; then sha512sum "$1" | cut -d' ' -f1
	else shasum -a 512 "$1" | cut -d' ' -f1; fi
}

prefetch_vcpkg_downloads() { # VCPKG_DIR
	local dl="$1/downloads" file sum url
	mkdir -p "$dl"
	while read -r file sum url; do
		[ -n "$file" ] || continue
		[ -f "$dl/$file" ] && [ "$(sha512_of "$dl/$file")" = "$sum" ] && continue
		log "fetching $file from an archive (its original site is gone)"
		if curl -fsSL --retry 3 -o "$dl/$file.part" "$url" && [ "$(sha512_of "$dl/$file.part")" = "$sum" ]; then
			mv "$dl/$file.part" "$dl/$file"
		else
			rm -f "$dl/$file.part"
			warn "could not fetch $file; vcpkg will try the original location"
		fi
	done <<<"$DEAD_DISTFILES"
}

# libomp for Apple clang. DSS links it from /usr/local (like its own build
# docs say), and the app bundle gets a copy, so it is installed there.
setup_openmp_macos() {
	if [ -n "${OpenMP_ROOT:-}" ] && [ -f "$OpenMP_ROOT/lib/libomp.dylib" ]; then
		printf '%s\n' "$OpenMP_ROOT"
		return
	fi
	if [ ! -f /usr/local/lib/libomp.dylib ] || [ ! -f /usr/local/include/omp.h ]; then
		log "installing libomp from $OPENMP_MAC_URL into /usr/local (needs sudo)"
		local tmp
		tmp="$(mktemp -d)"
		curl -fsSL -o "$tmp/openmp.tar.gz" "$OPENMP_MAC_URL"
		sudo tar -xzf "$tmp/openmp.tar.gz" -C /
		rm -rf "$tmp"
	fi
	printf '%s\n' /usr/local
}
