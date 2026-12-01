# shellcheck shell=bash

# Packages for the board-independent rootfs (installed with Recommends, like a
# stock Ubuntu install). Mirrors what the old ubuntu-server-rockchip metapackage
# and the livecd-rootfs ubuntu-cpc seed pulled in; board-specific packages live
# in config_image_hook__<board>.
export ROOTFS_PACKAGES="ubuntu-minimal,ubuntu-standard,ubuntu-server-minimal,ubuntu-server,\
openssh-server,initramfs-tools,u-boot-menu,u-boot-tools,\
linux-firmware,wireless-regdb,rfkill,wpasupplicant,bluez,\
fake-hwclock,mtd-utils,usb-modeswitch,usb-modeswitch-data,lm-sensors"
