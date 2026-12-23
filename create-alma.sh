#!/bin/bash
# AlmaLinux cloud images, same customization as create-rocky.sh.
# Keep the image's own cloud.cfg and rename the default user almalinux -> alma.
# Image source: https://wiki.almalinux.org/cloud/Generic-cloud
g() { sudo LIBGUESTFS_BACKEND=direct "$@"; }
cd "$(dirname "$0")" || exit 1
[ -d config ] || { echo "config/ not found: copy the whole build-cloud-image dir, not just the script" >&2; exit 1; }
mkdir -p images

# subshell + set -e: a failed step stops this image only, the next one still builds
build() (
  set -e
  v=$1 img=./images/alma_$1.qcow2
  echo "------ creating AlmaLinux $v ------"
  wget "https://repo.almalinux.org/almalinux/$v/cloud/x86_64/images/AlmaLinux-$v-GenericCloud-latest.x86_64.qcow2" -O "$img"
  g virt-customize -a "$img" \
    --install nfs-utils,cifs-utils,qemu-guest-agent \
    --mkdir /etc/docker \
    --mkdir /etc/systemd/system/getty@tty1.service.d \
    --upload ./config/alma/getty-autologin.conf:/etc/systemd/system/getty@tty1.service.d/autologin.conf \
    --chmod 0644:/etc/systemd/system/getty@tty1.service.d/autologin.conf \
    --run-command 'sed -i "s/^\([[:space:]]*name:\) almalinux$/\1 alma/" /etc/cloud/cloud.cfg' \
    --run-command 'grep -Eq "^[[:space:]]*name: alma$" /etc/cloud/cloud.cfg' \
    --copy-in ./config/daemon.json:/etc/docker \
    --run-command 'sed -i "s/^SELINUX=enforcing/SELINUX=permissive/" /etc/selinux/config' \
    --selinux-relabel
  g virt-sysprep -a "$img"
  touch "$img.ok" # success marker for cron-build-upload.sh
  echo "------ Done AlmaLinux $v ------"
)

build 8
build 9
build 10
