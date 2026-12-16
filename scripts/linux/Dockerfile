# Build environment for the Linux release: Ubuntu 22.04 (glibc 2.35), so the
# result runs on any distro from 2022 on, with GCC 13 for DSS's C++23.
FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8

RUN apt-get update && apt-get install -y --no-install-recommends \
        software-properties-common gpg-agent ca-certificates \
    && add-apt-repository -y ppa:ubuntu-toolchain-r/test \
    && apt-get update && apt-get install -y --no-install-recommends \
        gcc-13 g++-13 build-essential \
        git curl wget zip unzip tar xz-utils file patchelf pkg-config \
        python3 python3-venv python3-pip \
        autoconf autoconf-archive automake libtool bison flex nasm \
        libgl1-mesa-dev libglu1-mesa-dev libegl1-mesa-dev mesa-common-dev \
        libfontconfig1-dev libfreetype-dev libx11-dev libx11-xcb-dev \
        libxcb1-dev libxcb-cursor-dev libxcb-cursor0 libxcb-glx0-dev libxcb-icccm4-dev \
        libxcb-image0-dev libxcb-keysyms1-dev libxcb-randr0-dev libxcb-render-util0-dev \
        libxcb-shape0-dev libxcb-shm0-dev libxcb-sync-dev libxcb-util-dev \
        libxcb-xfixes0-dev libxcb-xinerama0-dev libxcb-xkb-dev libxext-dev \
        libxfixes-dev libxi-dev libxkbcommon-dev libxkbcommon-x11-dev \
        libxrender-dev libxrandr-dev libxxf86vm-dev libdbus-1-dev \
        libwayland-dev libwayland-egl1 libcurl4-openssl-dev \
    && update-alternatives --install /usr/bin/gcc gcc /usr/bin/gcc-13 100 \
        --slave /usr/bin/g++ g++ /usr/bin/g++-13 \
        --slave /usr/bin/gcov gcov /usr/bin/gcov-13 \
    && update-alternatives --install /usr/bin/cc cc /usr/bin/gcc 100 \
    && update-alternatives --install /usr/bin/c++ c++ /usr/bin/g++ 100 \
    && rm -rf /var/lib/apt/lists/*

# The work tree is bind-mounted and owned by the host user.
RUN git config --system --add safe.directory '*'
