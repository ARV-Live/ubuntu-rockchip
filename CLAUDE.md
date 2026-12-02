# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

This repo builds bootable Ubuntu disk images for the **Radxa ROCK 5B Plus** (Rockchip RK3588) single-board computer. It started as a trimmed fork of `Joshua-Riek/ubuntu-rockchip` (archived Sept 2025; its PPAs and kernel stop at 24.04/25.04), and now builds everything itself. Scope: **one board (`rock-5b-plus`) × one suite (`resolute` = Ubuntu 26.04 LTS) × one flavor (`server`)**. The output is a single `.img.xz`.

It is **not** an application codebase — there is no compiled app, no unit tests, and almost everything is Bash plus declarative shell-config files and Debian packaging.

## Build commands

The build **must run as root on an `arm64`-capable Linux host** with `mmdebstrap` (CI uses native `ubuntu-24.04-arm` runners). It does not run directly on this macOS dev machine, but single stages can be smoke-tested in a privileged arm64 container (OrbStack), e.g. `docker run --rm --privileged -v "$PWD":/w -w /w ubuntu:24.04 bash -c 'apt-get update && apt-get install -y mmdebstrap && SUITE=resolute ./scripts/build-multimedia.sh'`. Mind the Mac's free disk space; full image builds go through GitHub Actions.

```bash
# Full image: kernel (if missing) -> u-boot (if missing) -> multimedia (if missing) -> rootfs -> disk image
sudo ./build.sh --board=rock-5b-plus --suite=resolute --flavor=server

# Partial builds (each maps to a script in scripts/)
sudo ./build.sh --suite=resolute --kernel-only            # -> build/linux-*.deb
sudo ./build.sh --board=rock-5b-plus --uboot-only         # -> build/u-boot-rock-5b-plus_*.deb
sudo ./build.sh --suite=resolute --multimedia-only        # -> build/multimedia/*.deb
sudo ./build.sh --suite=resolute --flavor=server --rootfs-only  # -> build/ubuntu-*.rootfs.tar.xz

# Discover valid argument values
./build.sh --board=help     # lists config/boards/*  (only rock-5b-plus)
./build.sh --suite=help     # lists config/suites/*  (only resolute)
./build.sh --flavor=help    # lists config/flavors/* (server)

./build.sh --clean ...      # wipe build/ first (also unmounts stale chroot mounts)
./build.sh --verbose ...    # set -x
```

Artifacts: intermediate `.deb`/`.tar.xz` land in `build/` (gitignored), final images in `images/` (gitignored). Build logs are tee'd to `build/logs/build-<timestamp>.log`.

## Architecture: the build pipeline

`build.sh` is an argument parser + orchestrator. It sources the matching config files (which only `export` env vars and define shell-function hooks), then calls the `scripts/` in order. There is no state beyond env vars and files in `build/`.

```
config/suites/resolute.sh  ─┐  (RELASE_VERSION, KERNEL_REPO/BRANCH)
config/flavors/<flavor>.sh ─┼─ sourced into env by build.sh / each script (ROOTFS_PACKAGES)
config/boards/rock-5b-plus.sh ┘ (UBOOT_PACKAGE, UBOOT_RULES_TARGET, config_image_hook__rock-5b-plus())
            │
            ▼
build-kernel.sh      clones armbian/linux-rockchip @ KERNEL_BRANCH (rk-6.1-rkr7.2, Rockchip 6.1 BSP), applies packages/linux-rockchip/patches/*.patch and rk35xx-vendor.config (Armbian's, minus WERROR/debug info), `make bindeb-pkg` -> linux-image/linux-headers .debs
build-u-boot.sh      clones upstream u-boot (packages/u-boot-radxa-rk3588/debian/upstream), grafts our debian/, builds u-boot-rock-5b-plus_*.deb
build-multimedia.sh  in a throwaway mmdebstrap chroot of SUITE, builds mpp, librga, gstreamer1.0-rockchip1 from commits pinned in the script -> build/multimedia/*.deb
build-rootfs.sh      mmdebstrap of SUITE with ROOTFS_PACKAGES (+Recommends) and the old livecd-rootfs tweaks -> ubuntu-26.04-preinstalled-<flavor>-arm64.rootfs.tar.xz  (board-agnostic)
config-image.sh      extracts rootfs into build/rootfs, chroots in, installs the multimedia debs, runs config_image_hook__rock-5b-plus, installs u-boot + kernel, repacks -> *.rootfs.tar
build-image.sh       partitions a loopback disk image, lays down the rootfs, dd's u-boot to the raw disk, compresses -> images/*.img.xz (+ .sha256)
```

Key separation (inherited from upstream): **the rootfs is board-independent**; everything board-specific happens in `config-image.sh` (software/firmware via the chroot hook) and `build-image.sh` (partition layout + bootloader placement). The CI still reflects this — it builds each rootfs once (per flavor) and feeds it into the image build — even though only one board remains.

### The config layer (the main extension surface)

Board behavior lives entirely in `config/boards/rock-5b-plus.sh`. It exports metadata (`BOARD_NAME`, `BOARD_SOC`, ...), the U-Boot build target (`UBOOT_PACKAGE=u-boot-radxa-rk3588` + `UBOOT_RULES_TARGET=rock-5b-plus-rk3588`), `COMPATIBLE_SUITES`/`COMPATIBLE_FLAVORS` arrays, and defines a function:

- `config_image_hook__rock-5b-plus(rootfs, overlay, suite)` — runs **inside `config-image.sh`** after the multimedia debs and before u-boot/kernel are installed, with the chroot mounted. It `chroot ... apt-get install`s extra runtime packages (nodejs, GStreamer, NetworkManager/ModemManager, hostapd, nftables, v4l-utils, nginx, sqlite3, alsa-utils), copies files from `overlay/` (u-boot-menu drop-in, cloud-init NoCloud config, initramfs gzip, etc.), and `systemctl enable`s board services (`alsa-audio-config`, `cpu-governor`). This is the place to add board-specific runtime setup. There is no GPU userspace (panfork/libmali) and no MIPI camera engine by design.
- `build_image_hook__rock-5b-plus(writable)` — runs in `build-image.sh` after the rootfs is laid onto the image and right *before* `u-boot-update`, with `$1` = the mounted writable root. Used here to apply device-tree overlays: for each `.dts` in `scripts/overlays/`, `scripts/install-dt-overlay.sh` compiles it to a `.dtbo`, drops it in `/usr/lib/linux-image-<kver>/rockchip/overlay/`, and appends it to `U_BOOT_FDT_OVERLAYS` in `/etc/default/u-boot` so `u-boot-update` writes it into the extlinux config. Current overlay: `fan-cooling` (pin the pwm-fan speed). (The old `hdmiin-audio` overlay is gone: Armbian's DT already binds hdmiin-sound to the hdmirx codec.) This hook is the right place for anything that must touch the final on-disk image (dtbs, bootloader config) rather than the chroot.
- Kernel command line, DTB file and DTB dirs live in `overlay/etc/u-boot-menu/conf.d/rock-5b-plus.conf`. u-boot-menu sources conf.d **after** `/etc/default/u-boot`, so anything set there wins — don't set `U_BOOT_PARAMETERS` in `/etc/default/u-boot`.

`UBOOT_PACKAGE` points at `packages/u-boot-radxa-rk3588`, a Debian `debian/` overlay (`rules`, `targets.mk`, `upstream` pinning a git COMMIT/BRANCH, `patches/`, `rkbin/` blobs) grafted onto upstream U-Boot source. `UBOOT_RULES_TARGET` selects which board target inside that tree to build. (Upstream had four such trees for different SoC families; this fork keeps only the radxa-rk3588 one the ROCK 5B+ uses.)

### overlay/

Static files copied into images by the hooks: cloud-init seed (`boot/firmware/{meta-data,user-data,network-config}` — used for server images by `build-image.sh`), the `alsa-audio-config` script and unit, the u-boot-menu drop-in, and the settings formerly shipped by Joshua's `ubuntu-rockchip-settings` package (NoCloud datasource, getty wait, gzip initramfs, rfkill, serial TERM, `cpu-governor`). Files here are **not** installed automatically — the board's `config_image_hook__` must explicitly copy them in and enable services.

## CI (`.github/workflows/`)

- `build.yml` — manual (`workflow_dispatch`); the reference pipeline. Builds rootfs, kernel and multimedia in parallel (each cached), then the `build` job over `board=[rock-5b-plus]`. Matrix is hardcoded. **This is the workflow to dispatch when verifying a change** (`gh workflow run build.yml`).
- `nightly.yml` (cron, currently `disabled_fork`) and `release.yml` (manual) — generate their board/suite/flavor matrix dynamically by sourcing every `config/*` file, so they self-trim to whatever configs exist (now just rock-5b-plus/resolute). They build kernel/u-boot/multimedia inline in the image job (no prebuilt packages exist anymore).
- `stale.yml` — issue housekeeping.

Note: every job runs `git lfs fetch && git lfs checkout`. This fork does **not** actually use Git LFS (no `.gitattributes`; the U-Boot `rkbin/*.elf|*.bin` blobs are committed directly), so those steps are harmless no-ops. The CI dependency list (`apt-get install ...` in each workflow) is the authoritative set of host build dependencies.

## Conventions / gotchas

- The env var is misspelled **`RELASE_VERSION`** / `RELASE_NAME` (no second `E`) throughout — match the existing spelling, do not "fix" it or you'll break every script that reads it.
- `build.yml` hardcodes the suite→version mapping (`26.04`, kernel `6.1`) in artifact names; `nightly.yml`/`release.yml` derive it at runtime from `RELASE_VERSION` in `config/suites/resolute.sh`. If you ever re-add a suite, update both.
- Scripts assume a clean re-entrant `build/`: each guards work with `find ... | tail -n1` existence checks and skips recompiling if the `.deb`/`.tar.xz` already exists. To force a rebuild of one stage, delete its artifact from `build/` (or use `--clean`).
- No PPAs or prebuilt packages: the kernel tracks `armbian/linux-rockchip` @ `KERNEL_BRANCH` (CI cache keys on its HEAD + our config), U-Boot is pinned in `debian/upstream`, multimedia sources (`rockchip-linux/mpp`, `JeffyCN/mirrors` librga + gstreamer-rockchip) are pinned by commit in `build-multimedia.sh`. GStreamer itself is Ubuntu's (1.28.2 on resolute). To bump the kernel config, re-copy `config/kernel/linux-rk35xx-vendor.config` from `armbian/build`.
- There is exactly one kernel in the image; `config-image.sh` fails if anything pulls in a distro kernel (it would become the default boot entry).
