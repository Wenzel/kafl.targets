# Build environments for the kAFL targets. Fuzzing itself runs on the host.
#
#   make image             # linux-user, windows and uefi toolchains
#   make image-zephyr      # Zephyr workspace and its x86 SDK toolchain (large)

FROM ubuntu:24.04 AS targets
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential gcc-multilib g++-multilib git ca-certificates \
        busybox-static pax-utils python3-pyelftools cpio e2fsprogs bison file \
        mingw-w64 \
        nasm iasl uuid-dev python3 python-is-python3 \
    && rm -rf /var/lib/apt/lists/*

FROM ubuntu:24.04 AS zephyr
ARG DEBIAN_FRONTEND=noninteractive
ARG ZEPHYR_VERSION=v4.5.1
RUN apt-get update && apt-get install -y --no-install-recommends \
        git ca-certificates cmake ninja-build gperf device-tree-compiler \
        wget python3-venv xz-utils file make \
    && rm -rf /var/lib/apt/lists/*
ENV PATH=/opt/venv/bin:$PATH
# of the Zephyr modules, only FatFs (the fs app); the SDK version is the one Zephyr asks for
RUN python3 -m venv /opt/venv && pip install --no-cache-dir west \
    && west init --mr $ZEPHYR_VERSION -o=--depth=1 /opt/zephyrproject \
    && cd /opt/zephyrproject \
    && west config manifest.project-filter -- '-.*,+fatfs' \
    && west update --narrow -o=--depth=1 \
    && pip install --no-cache-dir -r zephyr/scripts/requirements-base.txt \
    && mkdir -m 777 zephyr/.cache \
    && west sdk install -d /opt/zephyr-sdk -t x86_64-zephyr-elf
ENV ZEPHYR_BASE=/opt/zephyrproject/zephyr \
    ZEPHYR_SDK_INSTALL_DIR=/opt/zephyr-sdk
