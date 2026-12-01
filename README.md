## Overview

Ubuntu 26.04 LTS (Resolute Raccoon) **Server** images for the **Radxa ROCK 5B Plus** (Rockchip RK3588).

This repository started as a stripped-down fork of [Joshua-Riek/ubuntu-rockchip](https://github.com/Joshua-Riek/ubuntu-rockchip), which was archived in September 2025 and never published 26.04 packages. It now builds every Rockchip-specific piece itself from pinned sources, without any PPAs:

| Component | Source |
|---|---|
| Kernel (Rockchip 6.1 BSP) | [armbian/linux-rockchip](https://github.com/armbian/linux-rockchip) `rk-6.1-rkr7.2` with Armbian's `rk35xx-vendor` config |
| U-Boot | Radxa U-Boot, pinned in `packages/u-boot-radxa-rk3588/debian/upstream` |
| Hardware video (`mpp`, `librga`, `gstreamer1.0-rockchip1`) | [rockchip-linux/mpp](https://github.com/rockchip-linux/mpp) and Rockchip's [mirrors](https://github.com/JeffyCN/mirrors), pinned in `scripts/build-multimedia.sh` |
| Root filesystem | Stock Ubuntu 26.04 via `mmdebstrap` |

There is no GPU userspace (panfork Mesa / libmali) and no MIPI camera engine; video encode/decode goes through the VPU (`mpp`) and RGA, which don't need them.

## Building an image

The build runs as root on an `arm64`-capable Linux host with `mmdebstrap` installed (this is what the CI does). See `CLAUDE.md` for the full build pipeline; the short version:

```bash
sudo ./build.sh --board=rock-5b-plus --suite=resolute --flavor=server
```

The final `.img.xz` lands in `images/`. CI artifacts are produced by the `Build` workflow under the repository's Actions tab.

## Installation

Use a good, reliable, and fast SD card. Most boot or stability problems come from an insufficient power supply or the SD card (a bad card, a bad reader, a corrupted write, or a card that is too slow).

Write the `xz`-compressed image (no need to unpack it first) to your SD card with a tool that verifies the result, such as [USBImager](https://bztsrc.gitlab.io/usbimager/) or [balenaEtcher](https://www.balena.io/etcher).

## Boot the system

Insert the SD card into the slot on the board and power on the device. The first boot may take up to two minutes, so please be patient.

## Login information

You can log in through HDMI, a serial console connection, or SSH. The predefined user is `ubuntu` and the password is `ubuntu`; you will be asked to change it on first login.

## HDMI-in audio

HDMI-in audio capture works out of the box: Armbian's ROCK 5B+ device tree binds the HDMI-RX sound card to the real `hdmirx` codec (the fix from [issue #1057](https://github.com/Joshua-Riek/ubuntu-rockchip/issues/1057) that this repo used to apply as an overlay).

---
> Ubuntu is a trademark of Canonical Ltd. Rockchip is a trademark of Fuzhou Rockchip Electronics Co., Ltd. The Ubuntu Rockchip project is not affiliated with Canonical Ltd or Fuzhou Rockchip Electronics Co., Ltd. All other product names, logos, and brands are property of their respective owners. The Ubuntu name is owned by [Canonical Limited](https://ubuntu.com/).
