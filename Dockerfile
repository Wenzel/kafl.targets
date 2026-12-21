# Build environments for the kAFL targets. Fuzzing itself runs on the host.
#
#   make image             # linux-user, windows and uefi toolchains
#   make image-zephyr      # Zephyr v2.3 workspace and SDK 0.11.3 (large)

FROM ubuntu:24.04 AS targets
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential gcc-multilib g++-multilib git ca-certificates \
        busybox-static pax-utils python3-pyelftools cpio e2fsprogs bison file \
        mingw-w64 \
        nasm iasl uuid-dev python3 python-is-python3 \
    && rm -rf /var/lib/apt/lists/*

# Zephyr v2.3 predates Python 3.12 and recent CMake: keep it on the Ubuntu of its time.
FROM ubuntu:20.04 AS zephyr
ARG DEBIAN_FRONTEND=noninteractive
ARG ZEPHYR_VERSION=v2.3.0
ARG SDK_VERSION=0.11.3
RUN apt-get update && apt-get install -y --no-install-recommends \
        git ca-certificates cmake ninja-build gperf ccache device-tree-compiler \
        wget python3-pip python3-setuptools python3-wheel python3-yaml \
        xz-utils file make gcc gcc-multilib bc \
    && rm -rf /var/lib/apt/lists/*
RUN pip3 install --no-cache-dir west \
    && west init --mr $ZEPHYR_VERSION /opt/zephyrproject \
    && cd /opt/zephyrproject && west update --narrow -o=--depth=1 \
    && pip3 install --no-cache-dir -r zephyr/scripts/requirements-base.txt \
    && mkdir -m 777 zephyr/.cache
# only the x86 toolchain out of the 900 MB installer
RUN wget -q -O /tmp/sdk.run https://github.com/zephyrproject-rtos/sdk-ng/releases/download/v$SDK_VERSION/zephyr-sdk-$SDK_VERSION-setup.run \
    && bash /tmp/sdk.run --noexec --target /tmp/sdk \
    && mkdir /opt/zephyr-sdk \
    && tar -C /opt/zephyr-sdk -jxf /tmp/sdk/x86_64-zephyr-elf.tar.bz2 \
    && tar -C /opt/zephyr-sdk -jxf /tmp/sdk/cmake.tar.bz2 \
    && echo $SDK_VERSION > /opt/zephyr-sdk/sdk_version \
    && rm -rf /tmp/sdk.run /tmp/sdk
ENV ZEPHYR_BASE=/opt/zephyrproject/zephyr \
    ZEPHYR_SDK_INSTALL_DIR=/opt/zephyr-sdk \
    ZEPHYR_TOOLCHAIN_VARIANT=zephyr
