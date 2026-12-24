# DSSP

![Static Badge](https://img.shields.io/badge/CLAUDE-VIBECODED?style=for-the-badge&logo=claude&label=VIBECODED&labelColor=%23333333&color=%23de7356) [![AUR Version](https://img.shields.io/aur/version/deepskystacker-bin?style=for-the-badge&logo=archlinux)](https://aur.archlinux.org/packages/deepskystacker-bin) [![AUR Version](https://img.shields.io/aur/version/deepskystacker-git?style=for-the-badge&logo=archlinux)](https://aur.archlinux.org/packages/deepskystacker-git)

<p align="center"><img src="icons/deepskystacker.svg" alt="DeepSkyStacker icon: red, green and blue cards stacked" width="128"></p>

Portable builds of [DeepSkyStacker][dss] for Linux, macOS and Windows: download, unpack, run. No installer, no root, nothing written outside your home folder.

> [!NOTE]
> DSSP is not part of the DeepSkyStacker project. It builds the unmodified upstream sources (the `DSS` submodule); only the packaging differs. Report problems with DeepSkyStacker itself [upstream][dss-issues], and problems with these packages [here][issues].

Upstream publishes installers only. The Linux one needs `sudo`, installs into `/opt` and often fails with `GLIBCXX_3.4.32 not found`; the macOS one is a signed installer package. This repository builds the same release tags as plain portable packages, and the build scripts work on your own machine too.

| Part | Binary | Use it for |
| --- | --- | --- |
| DeepSkyStacker | `DeepSkyStacker` | registering and stacking images (the main program) |
| DeepSkyStacker Live | `DeepSkyStackerLive` | stacking while you capture |
| DeepSkyStacker CL | `DeepSkyStackerCL` | stacking from the command line or scripts |

## Downloads

Every [release][releases] here has the same tag as the [upstream release][dss-releases] it was built from, and the same pre-release status. At each tag the `DSS` submodule points at the upstream commit of that tag. New upstream releases are picked up once a day.

| Platform | File | Requires |
| --- | --- | --- |
| Linux x86_64 | `DeepSkyStacker-<tag>-linux-x86_64.AppImage` | glibc 2.35+ (Ubuntu 22.04, Debian 12, Fedora 36 or newer) |
| Linux x86_64 | `DeepSkyStacker-<tag>-linux-x86_64-appdir.tar.gz` | the AppImage's contents, unpacked; runs from any folder |
| Linux x86_64 | `DeepSkyStacker-<tag>-linux-x86_64-usr.tar.gz` | a `/usr` tree for unpacking into `/` or a package |
| macOS Apple Silicon | `DeepSkyStacker-<tag>-macos-arm64.zip` | macOS 26+ (see below) |
| macOS Intel | `DeepSkyStacker-<tag>-macos-x86_64.zip` | macOS 26+ (see below) |
| Windows x64 | `DeepSkyStacker-<tag>-windows-x64.zip` | Windows 10/11 64-bit |

`SHA256SUMS.txt` in each release has the checksums.

### Arch Linux (AUR)

| Package | Install | Builds from |
| --- | --- | --- |
| [`deepskystacker-bin`](https://aur.archlinux.org/packages/deepskystacker-bin) | `paru -S deepskystacker-bin` | the `-usr.tar.gz` of the latest release here, with its own Qt in `/usr/lib/deepskystacker` |
| [`deepskystacker-git`](https://aur.archlinux.org/packages/deepskystacker-git) | `paru -S deepskystacker-git` | the `main` branch, compiled against the system's Qt and libraries |

Both install `DeepSkyStacker`, `DeepSkyStackerLive`, `DeepSkyStackerCL` (also as `DSSCL`), the desktop entries, icons and the `.dssfilelist` file type. The PKGBUILDs are in [`aur/`](aur).

## Running the portable builds

### Linux

```sh
chmod +x DeepSkyStacker-6.3.0-linux-x86_64.AppImage
./DeepSkyStacker-6.3.0-linux-x86_64.AppImage          # DeepSkyStacker
./DeepSkyStacker-6.3.0-linux-x86_64.AppImage live     # DeepSkyStacker Live
./DeepSkyStacker-6.3.0-linux-x86_64.AppImage cl ...   # DeepSkyStackerCL with its arguments
```

A symlink to the AppImage named `DeepSkyStackerLive` or `DeepSkyStackerCL` (or `DSSCL`) starts that program. If your system has no FUSE, run the AppImage with `--appimage-extract-and-run`, or use the `-appdir` tarball: unpack it and run `DeepSkyStacker`, `DeepSkyStackerLive` or `DeepSkyStackerCL` in its top folder.

The `-usr` tarball has the usual system layout, for installing system-wide or building a distribution package from:

| Path | Contents |
| --- | --- |
| `usr/bin/` | `DeepSkyStacker`, `DeepSkyStackerLive`, `DeepSkyStackerCL` and `DSSCL` (symlinks) |
| `usr/lib/deepskystacker/` | the programs, help files and private copies of Qt and the other libraries, so the system's Qt is not touched |
| `usr/share/` | `.desktop` files, icons, the `.dssfilelist` MIME type, docs and the license |

```sh
sudo tar -xzf DeepSkyStacker-6.3.0-linux-x86_64-usr.tar.gz -C /
sudo update-mime-database /usr/share/mime
```

The help (**Help** button) opens the `.chm` files with `kchmviewer`, as upstream does. Install `kchmviewer` from your distribution if you want the help.

#### Themes

The portable builds carry their own Qt, so they cannot load the styles of the system's Qt (Breeze, Kvantum). What they follow:

- a [qt6ct](https://www.opencode.net/trialuser/qt6ct) setup, when `QT_QPA_PLATFORMTHEME=qt6ct` is set: colour scheme, fonts, icon theme and style sheets. A style from the system's Qt named there falls back to Fusion. The bundled qt6ct 0.11 is built for the bundled Qt and reads your existing `~/.config/qt6ct`.
- otherwise the dark or light preference of the desktop, through xdg-desktop-portal.

The `deepskystacker-git` AUR package uses the system's Qt and with it every installed style.

### macOS

The macOS builds are made on macOS 26 with Xcode 26. DSS 6.3.0's star-matching library (skyshot-solver) uses `std::from_chars` for floating-point numbers, which Apple's C++ library only ships from macOS 26 on, so older macOS versions cannot run these builds even though DSS itself targets 13.4.

Unzip, then move `DeepSkyStacker.app` and `DeepSkyStackerLive.app` wherever you like. The apps are ad-hoc signed, not notarised, so macOS blocks them the first time. Clear the quarantine flag once:

```sh
xattr -dr com.apple.quarantine DeepSkyStacker.app DeepSkyStackerLive.app
```

The command-line tool is inside the bundle: `DeepSkyStacker.app/Contents/MacOS/DeepSkyStackerCL`. To call it as `DSSCL`:

```sh
sudo ln -sf "$PWD/DeepSkyStacker.app/Contents/MacOS/DeepSkyStackerCL" /usr/local/bin/DSSCL
```

### Windows

Unzip the folder anywhere (a USB stick works) and run `DeepSkyStacker.exe`, `DeepSkyStackerLive.exe` or `DeepSkyStackerCL.exe`. The Visual C++ runtime and OpenMP DLLs are included. If SmartScreen blocks it: right-click the zip, **Properties → Unblock**, then unzip again.

DeepSkyStacker keeps its settings in the usual per-user place (registry on Windows, `~/.config` on Linux, `~/Library/Preferences` on macOS), so a portable copy and an installed one share settings.

## Building from source

The DeepSkyStacker sources are the `DSS` submodule ([deepskystacker/DSS][dss]), pinned to the release this branch or tag builds. `build.sh` does everything [upstream's setup notes][dss-linux] describe by hand: it reads the Qt version DSS asks for, downloads that Qt with [aqtinstall][aqt], sets up [vcpkg][vcpkg] for the dependencies, builds, installs and packs the result into `dist/`. Everything it downloads goes into `work/`.

```sh
git clone --recursive https://github.com/TheElevatedOne/DSSP.git
cd DSSP
./build.sh                # builds the DSS version the submodule is at
./build.sh 6.2.2          # switches the submodule to another DSS tag first
./build.sh --help         # all options
```

The first build takes a while (30–90 min) because vcpkg compiles every dependency; the compiled packages are cached in `work/vcpkg-cache`, so later builds skip that.

| Option | What it does |
| --- | --- |
| `-s, --src DIR` | build another DSS checkout instead of the submodule |
| `-c, --container` | Linux: build inside the Ubuntu 22.04 container (podman or docker), the way releases are built |
| `--qt DIR` | use your own Qt kit (e.g. `~/Qt/6.12.1/gcc_64`) instead of downloading one |
| `--vcpkg DIR` | use your own vcpkg checkout |
| `--no-package` | stop after `cmake --install` |
| `--clean` | throw away the build tree for that tag first |

### Linux

With podman or docker installed, nothing else is needed:

```sh
./build.sh 6.3.0 --container
```

To build directly on your system instead you need GCC 13 or newer (C++23), Python 3, git, curl, zip, unzip, `patchelf`, `file`, the autotools (`autoconf autoconf-archive automake libtool`), the OpenGL/X11/xcb/xkbcommon/Wayland development headers Qt needs, and `libcurl` headers. [`scripts/linux/Dockerfile`][dockerfile] has the exact Ubuntu package list. A binary built on a newer distribution only runs on distributions at least as new.

#### Against the system's Qt and libraries

For a distribution package there is a second build that uses no vcpkg, no downloaded Qt and no network: [`scripts/linux/build-system.sh`][build-system] compiles DSS against the installed Qt 6 and libraries. The two dependencies distributions do not package, SmtpClient-for-Qt and skyshot-solver, are the `deps/` submodules (at the commits DSS pins) and are linked statically.

```sh
git submodule update --init
scripts/linux/build-system.sh build
scripts/linux/build-system.sh install --destdir "$PWD/pkgroot"    # or without --destdir, as root, into /usr
```

It needs `cmake`, `ninja`, `pkg-config`, a C++23 compiler and the development files of Qt 6.12.1 or newer (base, svg, tools), boost, cfitsio, curl, exiv2, expat, libraw, libtiff and zlib. On Arch: `pacman -S --needed base-devel cmake ninja boost qt6-base qt6-svg qt6-tools cfitsio curl exiv2 expat libraw libtiff zlib`. The result has the same `/usr` layout as the `-usr` tarball, without the bundled libraries. This is what `deepskystacker-git` runs.

### macOS

Needs macOS 26 with Xcode 26 or its Command Line Tools (`xcode-select --install`), Python 3, and from Homebrew:

```sh
brew install autoconf autoconf-archive automake libtool pkg-config
./build.sh 6.3.0
```

The build asks for `sudo` once to put `libomp` (from [mac.r-project.org][openmp]) into `/usr/local`, where DSS's CMake files expect it. It builds for the architecture of the Mac it runs on.

### Windows

Needs Visual Studio 2022 or newer with **Desktop development with C++**, [Git for Windows][git] and Python 3. In PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File build.ps1 6.3.0
```

`build.ps1` loads the Visual Studio x64 environment and runs `build.sh` with Git Bash.

### What is changed in the DSS sources

The submodule itself stays untouched: `build.sh` exports it to `work/src/<tag>`, where [`scripts/patch-source.sh`][patch] makes small edits to the CMake files, and nothing in the C++ code:

- files DSS copies to `~/build` go to the work directory instead
- macOS: the Developer ID signing, notarisation timestamp and keychain unlock are dropped (they need the upstream author's certificate); the bundles are ad-hoc signed instead
- Linux: the executables link `libstdc++` statically (a CMake flag, not a source edit), which is what removes the `GLIBCXX` errors
- `build-system.sh` only: DSS's compiler flags keep your `CXXFLAGS`, and `-Werror` is dropped, because compilers newer than upstream's warn about more

## Releases and CI

| Workflow | Runs | Does |
| --- | --- | --- |
| [`sync.yml`][sync] | daily, or by hand | for each upstream release from 6.3.0 on with no release here: moves the submodule to it (on `main` for final releases, on a side commit for pre-releases and older tags), tags that commit with the same name and starts `build.yml`; a tag whose last build failed is not retried |
| [`build.yml`][build] | on a tag push, or by hand with a tag | builds Linux (in the container), macOS arm64 and x86_64, and Windows, then publishes the release with the upstream tag |

To build an older or skipped tag: **Actions → Build → Run workflow** on `main`, enter the DSS tag; when it succeeds, the tag is created here with the submodule at that DSS tag. Tags before 6.3.0 may need other Qt or tool versions than these scripts set up.

## Icons

[`icons/`](icons) has the DeepSkyStacker icon redrawn as SVG, traced from upstream's 512 px PNG: [`deepskystacker.svg`](icons/deepskystacker.svg) with the original gradients (used in the Linux packages as the scalable icon), and [`deepskystacker-flat.svg`](icons/deepskystacker-flat.svg) with flat colours.

## Links

- DeepSkyStacker: [repository][dss], [website](http://deepskystacker.free.fr), [releases][dss-releases]
- Upstream build notes: [Linux][dss-linux], [macOS][dss-macos]

## License

DeepSkyStacker is licensed under the [BSD 3-Clause License][dss-license]; the packages here carry its `LICENSE` file. The build scripts in
this repository are under the same licence, see [LICENSE](LICENSE).

[dss]: https://github.com/deepskystacker/DSS
[dss-issues]: https://github.com/deepskystacker/DSS/issues
[dss-releases]: https://github.com/deepskystacker/DSS/releases
[dss-license]: https://github.com/deepskystacker/DSS/blob/master/LICENSE
[dss-linux]: https://github.com/deepskystacker/DSS/blob/master/Setup%20Linux.txt
[dss-macos]: https://github.com/deepskystacker/DSS/blob/master/Setup%20MacOS.txt
[issues]: https://github.com/TheElevatedOne/DSSP/issues
[releases]: https://github.com/TheElevatedOne/DSSP/releases
[aqt]: https://github.com/miurahr/aqtinstall
[vcpkg]: https://github.com/microsoft/vcpkg
[openmp]: https://mac.r-project.org/openmp/
[git]: https://git-scm.com/download/win
[dockerfile]: scripts/linux/Dockerfile
[build-system]: scripts/linux/build-system.sh
[patch]: scripts/patch-source.sh
[sync]: .github/workflows/sync.yml
[build]: .github/workflows/build.yml
