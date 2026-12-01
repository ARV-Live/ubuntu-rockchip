#!/bin/bash
#
# Build the Rockchip hardware video userspace as .debs for the target suite:
#   mpp      (VPU encode/decode)      -> librockchip-mpp1, librockchip-mpp-dev, ...
#   librga   (RGA 2D scale/convert)   -> librga2, librga-dev
#   gst      (GStreamer mpp elements) -> gstreamer1.0-rockchip1
#
# The packages must link against the target suite's libraries (glibc,
# GStreamer), not the build host's, so they are built inside a throwaway
# mmdebstrap chroot of ${SUITE}. This script copies itself into that chroot and
# re-runs with --in-chroot to do the actual builds.

set -eE
trap 'echo Error: in $0 on line $LINENO' ERR

# name  repo  commit   (built in this order: gst build-depends on the other two)
SOURCES=(
    "mpp https://github.com/rockchip-linux/mpp.git 9b56348cc61393c84662e6d6dd78feae67773a36"
    "librga https://github.com/JeffyCN/mirrors.git 57a1067a246c71fa6c9a355d1668884fda155dd5"
    "gstreamer-rockchip https://github.com/JeffyCN/mirrors.git d33af1daedf36247782d57d6539bdd1162a1dd07"
)

if [ "$1" == "--in-chroot" ]; then
    export DEBIAN_FRONTEND=noninteractive
    # mk-build-deps (equivs) derives a maintainer address from `hostname -f`
    echo "127.0.1.1 $(hostname)" >> /etc/hosts
    mkdir -p /src /out
    for src in "${SOURCES[@]}"; do
        read -r name repo commit <<< "${src}"
        git init -q "/src/${name}"
        git -C "/src/${name}" fetch -q --depth=1 "${repo}" "${commit}"
        git -C "/src/${name}" checkout -q FETCH_HEAD
        cd "/src/${name}"
        mk-build-deps -i -r -t 'apt-get -y --no-install-recommends' debian/control
        dpkg-buildpackage -b -uc -us
        # Install what was just built so the next source can build-depend on it
        find /src -maxdepth 1 -name '*.deb' -newer debian/control -exec cp {} /out/ \;
        apt-get -y install /out/*.deb
    done
    exit 0
fi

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

if [ -n "$(find multimedia -name 'gstreamer1.0-rockchip1_*.deb' 2> /dev/null)" ]; then
    exit 0
fi

rm -rf multimedia && mkdir multimedia
mirror=http://ports.ubuntu.com/ubuntu-ports
mmdebstrap --arch=arm64 --variant=buildd \
    --include=ca-certificates,git,devscripts,equivs \
    --customize-hook="copy-in ../scripts/build-multimedia.sh /tmp" \
    --customize-hook='chroot "$1" bash /tmp/build-multimedia.sh --in-chroot' \
    --customize-hook='sync-out /out multimedia' \
    "${SUITE}" /dev/null \
    "deb ${mirror} ${SUITE} main universe" \
    "deb ${mirror} ${SUITE}-updates main universe"

# Debug symbol packages are not shipped
rm -f multimedia/*-dbgsym_*.deb multimedia/*.ddeb
ls -l multimedia
