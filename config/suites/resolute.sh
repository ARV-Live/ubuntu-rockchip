# shellcheck shell=bash

export RELASE_NAME="Ubuntu 26.04 LTS (Resolute Raccoon)"
export RELASE_VERSION="26.04"

# Rockchip vendor (BSP) 6.1 kernel, maintained by Armbian. Built with the
# Armbian config vendored in packages/linux-rockchip/rk35xx-vendor.config.
export KERNEL_REPO="https://github.com/armbian/linux-rockchip.git"
export KERNEL_BRANCH="rk-6.1-rkr7.2"
