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

stamp=$(mktemp); trap 'rm -f "$stamp"' EXIT
for s in create-centos.sh create-rocky.sh create-alma.sh create-oracle.sh \
         create-fedora.sh create-debian.sh create-ubuntu.sh; do
  ./"$s" || echo "WARN: $s exited $?"
done

# only images touched by this run, so a failed build never re-uploads a stale file
mapfile -t files < <(find images -name '*.qcow2' -newer "$stamp" 2>/dev/null)
[ "${#files[@]}" -gt 0 ] || { echo "no images built, nothing to upload"; exit 1; }

scp_cmd=(scp -O -o StrictHostKeyChecking=accept-new)
[ -r "$PASS_FILE" ] && scp_cmd=(sshpass -f "$PASS_FILE" "${scp_cmd[@]}")
"${scp_cmd[@]}" "${files[@]}" "$NAS:$DEST/" || { echo "ERROR: scp failed"; exit 1; }
echo "===== $(date) uploaded ${#files[@]} images ====="
