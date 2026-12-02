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

if [[ -z ${FLAVOR} ]]; then
    echo "Error: FLAVOR is not set"
    exit 1
fi

# shellcheck source=/dev/null
source "../config/flavors/${FLAVOR}.sh"

rootfs_tar="ubuntu-${RELASE_VERSION}-preinstalled-${FLAVOR}-arm64.rootfs.tar.xz"
if [[ -f ${rootfs_tar} ]]; then
    exit 0
fi

# Bootstrap the rootfs. On a foreign-arch host mmdebstrap uses qemu-user via
# binfmt automatically. The chroot hooks carry over what the old livecd-rootfs
# ubuntu-cpc build did; 99mmdebstrap holds the build-time apt options and must
# not ship in the image. systemd-networkd must be enabled like on Ubuntu's own
# images: on first boot cloud-init writes the netplan config after systemd has
# planned the boot, so netplan's runtime enablement alone never starts it
# (eth0 stays down).
chroot_dir=rootfs-base
mirror=http://ports.ubuntu.com/ubuntu-ports
components="main restricted universe multiverse"
rm -rf "${chroot_dir}" && mkdir -p "${chroot_dir}"
mmdebstrap --arch=arm64 \
    --aptopt='APT::Install-Recommends "true"' \
    --include="${ROOTFS_PACKAGES}" \
    --customize-hook='chroot "$1" apt-get -y purge flash-kernel fwupd' \
    --customize-hook='chroot "$1" sh -c "for g in admin netdev lxd; do groupadd -f -r \$g; done"' \
    --customize-hook='chroot "$1" locale-gen en_US.UTF-8' \
    --customize-hook='chroot "$1" systemctl enable systemd-networkd' \
    --customize-hook='chroot "$1" sh -c "! command -v pro > /dev/null || pro config set apt_news=false"' \
    --customize-hook='rm -f "$1/etc/apt/apt.conf.d/99mmdebstrap"' \
    "${SUITE}" "${chroot_dir}" \
    "deb ${mirror} ${SUITE} ${components}" \
    "deb ${mirror} ${SUITE}-updates ${components}" \
    "deb ${mirror} ${SUITE}-security ${components}"

# Files a regular Ubuntu install would have that mmdebstrap does not create
echo "ubuntu" > "${chroot_dir}/etc/hostname"
echo 'LANG="C.UTF-8"' > "${chroot_dir}/etc/default/locale"
cat > "${chroot_dir}/etc/hosts" << EOF
127.0.0.1 localhost

::1     ip6-localhost ip6-loopback
fe00::0 ip6-localnet
ff00::0 ip6-mcastprefix
ff02::1 ip6-allnodes
ff02::2 ip6-allrouters
EOF
ln -sf ../run/systemd/resolve/stub-resolv.conf "${chroot_dir}/etc/resolv.conf"

# Quieter server: no apport, release-upgrade prompts, or motd news
[ -f "${chroot_dir}/etc/default/apport" ] && sed -i 's/enabled=1/enabled=0/' "${chroot_dir}/etc/default/apport"
[ -f "${chroot_dir}/etc/update-manager/release-upgrades" ] && sed -i 's/^Prompt=.*/Prompt=never/' "${chroot_dir}/etc/update-manager/release-upgrades"
[ -f "${chroot_dir}/etc/default/motd-news" ] && sed -i 's/ENABLED=1/ENABLED=0/' "${chroot_dir}/etc/default/motd-news"

# AppArmor stays masked as on the old image: Ubuntu 26.04's profiles target
# Ubuntu's own kernels, not the Rockchip 6.1 vendor kernel.
ln -sf /dev/null "${chroot_dir}/etc/systemd/system/apparmor.service"

# Tar the entire rootfs
(cd "${chroot_dir}" && tar -p -c --sort=name --xattrs --xattrs-include='*' ./*) | xz -3 -T0 > "${rootfs_tar}"
rm -rf "${chroot_dir}"
