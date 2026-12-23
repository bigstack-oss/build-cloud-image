#!/bin/bash
# Oracle Linux cloud images, same customization as create-rocky.sh.
# Keeps the image's own cloud.cfg (it matches the shipped cloud-init) and only renames
# the default user cloud-user -> oracle. Note: oracle-database-preinstall also creates
# an "oracle" user (uid 54321); on DB VMs that user already exists with cloud-init's uid.
g() { sudo LIBGUESTFS_BACKEND=direct "$@"; }
cd "$(dirname "$0")" || exit 1
[ -d config ] || { echo "config/ not found: copy the whole build-cloud-image dir, not just the script" >&2; exit 1; }
mkdir -p images

# subshell + set -e: a failed step stops this image only, the next one still builds
build() (
  set -e
  v=$1 img=./images/oracle_$1.qcow2
  echo "------ creating Oracle Linux $v ------"
  # Oracle has no "latest" link: bump the update/build when a new KVM image is published
  # (https://yum.oracle.com/oracle-linux-templates.html)
  wget "https://yum.oracle.com/templates/OracleLinux/OL$v/$2" -O "$img"
  g virt-customize -a "$img" \
    --install nfs-utils,cifs-utils,qemu-guest-agent \
    --mkdir /etc/docker \
    --mkdir /etc/systemd/system/getty@tty1.service.d \
    --upload ./config/oracle/getty-autologin.conf:/etc/systemd/system/getty@tty1.service.d/autologin.conf \
    --chmod 0644:/etc/systemd/system/getty@tty1.service.d/autologin.conf \
    --run-command 'sed -i "s/^\([[:space:]]*name:\) cloud-user$/\1 oracle/" /etc/cloud/cloud.cfg' \
    --run-command 'grep -Eq "^[[:space:]]*name: oracle$" /etc/cloud/cloud.cfg' \
    --copy-in ./config/daemon.json:/etc/docker \
    --run-command 'sed -i "s/^SELINUX=enforcing/SELINUX=permissive/" /etc/selinux/config' \
    --selinux-relabel
  g virt-sysprep -a "$img"
  touch "$img.ok" # success marker for cron-build-upload.sh
  echo "------ Done Oracle Linux $v ------"
)

build 8  u10/x86_64/OL8U10_x86_64-kvm-b287.qcow2
build 9  u8/x86_64/OL9U8_x86_64-kvm-b293.qcow2
build 10 u1/x86_64/OL10U1_x86_64-kvm-b291.qcow2
