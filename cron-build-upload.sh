#!/bin/bash
# Build all cloud images, then scp -O the ones built in this run to the Synology NAS.
# Auth: ssh key for the NAS user, or a password file (chmod 600) read via sshpass -f.
# Cron needs passwordless sudo for this user (the create-*.sh scripts call sudo).
NAS=cron.job@10.32.0.200
DEST=/volume1/docker/minio/downloads/cloud-images
PASS_FILE=${NAS_PASS_FILE:-$HOME/.nas-cron-pass}
cd "$(dirname "$0")" || exit 1
mkdir -p images logs
exec >> "logs/build-$(date +%F).log" 2>&1
echo "===== $(date) start ====="

rm -f images/*.ok
for s in create-centos.sh create-rocky.sh create-alma.sh create-oracle.sh \
         create-fedora.sh create-debian.sh create-ubuntu.sh; do
  ./"$s" || echo "WARN: $s exited $?"
done

# upload only images whose build finished (create-*.sh touch <img>.ok after sysprep);
# a half-customized image from a failed step has no marker and is skipped
files=()
for m in images/*.qcow2.ok; do [ -e "$m" ] && files+=("${m%.ok}"); done
[ "${#files[@]}" -gt 0 ] || { echo "no images built, nothing to upload"; exit 1; }

# pinned host key: provision once with  ssh-keyscan 10.32.0.200 > ~/.nas-known-hosts
# and verify the fingerprint out of band. No trust-on-first-use.
KNOWN_HOSTS=${NAS_KNOWN_HOSTS:-$HOME/.nas-known-hosts}
[ -r "$KNOWN_HOSTS" ] || { echo "ERROR: $KNOWN_HOSTS missing"; exit 1; }
scp_cmd=(scp -O -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$KNOWN_HOSTS")
[ -r "$PASS_FILE" ] && scp_cmd=(sshpass -f "$PASS_FILE" "${scp_cmd[@]}")
"${scp_cmd[@]}" "${files[@]}" "$NAS:$DEST/" || { echo "ERROR: scp failed"; exit 1; }
echo "===== $(date) uploaded ${#files[@]} images ====="
