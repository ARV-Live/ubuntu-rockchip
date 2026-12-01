# shellcheck shell=bash

export BOARD_NAME="Radxa ROCK 5B Plus"
export BOARD_MAKER="Radxa"
export BOARD_SOC="Rockchip RK3588"
export BOARD_CPU="ARM Cortex A76 / A55"
export UBOOT_PACKAGE="u-boot-radxa-rk3588"
export UBOOT_RULES_TARGET="rock-5b-plus-rk3588"
export COMPATIBLE_SUITES=("resolute")
export COMPATIBLE_FLAVORS=("server")

function config_image_hook__rock-5b-plus() {
    local rootfs="$1"
    local overlay="$2"

    # Install additional runtime packages for the image (all stock Ubuntu;
    # gstreamer1.0-rockchip1 was already installed from build/multimedia by
    # config-image.sh). (The request listed "alsa", which is not a real Ubuntu
    # package, so alsa-utils is installed instead.)
    chroot "${rootfs}" apt-get -y install \
        nodejs \
        npm \
        gstreamer1.0-tools \
        gstreamer1.0-plugins-base \
        gstreamer1.0-plugins-good \
        gstreamer1.0-plugins-bad \
        gstreamer1.0-plugins-ugly \
        gstreamer1.0-libav \
        gstreamer1.0-alsa \
        network-manager \
        modemmanager \
        hostapd \
        nftables \
        v4l-utils \
        nginx \
        sqlite3 \
        alsa-utils \
        libasound2-dev

    # Install pnpm globally via npm (there is no apt package for it). Baked
    # into the image so it is available offline to every user on PATH.
    chroot "${rootfs}" npm install -g pnpm

    # Fix and configure audio device
    mkdir -p "${rootfs}/usr/lib/scripts"
    cp "${overlay}/usr/lib/scripts/alsa-audio-config" "${rootfs}/usr/lib/scripts/alsa-audio-config"
    cp "${overlay}/usr/lib/systemd/system/alsa-audio-config.service" "${rootfs}/usr/lib/systemd/system/alsa-audio-config.service"
    chroot "${rootfs}" systemctl enable alsa-audio-config

    # Classic interface names (eth0/wlan0): mask systemd's predictable
    # naming .link so udev keeps the kernel-assigned names. Independent of the
    # net.ifnames=0 kernel parameter in etc/u-boot-menu/conf.d/rock-5b-plus.conf;
    # either alone yields classic names.
    mkdir -p "${rootfs}/etc/systemd/network"
    ln -sf /dev/null "${rootfs}/etc/systemd/network/99-default.link"

    # Boot menu: kernel command line (serial console, net.ifnames=0) and DTB paths.
    # Plus settings formerly shipped by the (abandoned) ubuntu-rockchip-settings
    # package: cloud-init NoCloud seed on the CIDATA partition, getty waits for
    # cloud-init, gzip initramfs (the vendor U-Boot cannot read zstd), rfkill
    # defaults, TERM on the serial console, and the performance CPU governor.
    local f
    for f in etc/u-boot-menu/conf.d/rock-5b-plus.conf \
             etc/cloud/cloud.cfg.d/99-fake-cloud.cfg \
             etc/systemd/system/cloud-config.service.d/getty-wait.conf \
             etc/initramfs-tools/conf.d/rockchip-gzip.conf \
             etc/modprobe.d/rfkill.conf \
             usr/lib/systemd/system/serial-getty@.service.d/10-term.conf \
             usr/lib/systemd/system/cpu-governor.service; do
        install -D -m 644 "${overlay}/${f}" "${rootfs}/${f}"
    done
    chroot "${rootfs}" systemctl enable cpu-governor

    return 0
}

# Runs in build-image.sh after the rootfs is laid down on the image and
# right before u-boot-update, with $1 = the mounted writable root.
function build_image_hook__rock-5b-plus() {
    local writable="$1"

    # Apply device-tree overlays right before u-boot-update writes the extlinux
    # config. Each .dts is compiled to a .dtbo and registered in U_BOOT_FDT_OVERLAYS.
    local here overlays
    here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
    overlays="${here}/../../scripts/overlays"

    # Constant fan speed: pin the pwm-fan (fan0) cooling-levels high.
    "${here}/../../scripts/install-dt-overlay.sh" "${writable}" "${overlays}/fan-cooling.dts"

    return 0
}
