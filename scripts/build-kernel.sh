#!/bin/bash

set -eE
trap 'echo Error: in $0 on line $LINENO' ERR

if [ "$(id -u)" -ne 0 ]; then
    echo "Please run as root"
    exit 1
fi

cd "$(dirname -- "$(readlink -f -- "$0")")" && cd ..
mkdir -p build && cd build

if [[ -z ${SUITE} ]]; then
    echo "Error: SUITE is not set"
    exit 1
fi

# shellcheck source=/dev/null
source "../config/suites/${SUITE}.sh"

# Clone the kernel repo
if ! git -C linux-rockchip pull; then
    git clone --progress -b "${KERNEL_BRANCH}" "${KERNEL_REPO}" linux-rockchip --depth=1
fi

cd linux-rockchip
git checkout "${KERNEL_BRANCH}"

export ARCH=arm64
export CROSS_COMPILE=aarch64-linux-gnu-
export LANG=C

# Armbian's rk35xx vendor config, minus -Werror (our toolchain differs from
# Armbian's) and debug info (doubles build time and produces a huge -dbg deb).
cp ../../packages/linux-rockchip/rk35xx-vendor.config .config
./scripts/config --disable WERROR --disable DEBUG_INFO_DWARF5 --disable DEBUG_INFO_BTF --enable DEBUG_INFO_NONE
make olddefconfig

# Compile the kernel into deb packages (linux-image, linux-headers, linux-libc-dev)
# in build/. DTBs land in /usr/lib/linux-image-<kver>/rockchip/.
make -j"$(nproc)" LOCALVERSION=-rockchip KDEB_PKGVERSION="$(make -s kernelversion)-1" bindeb-pkg
