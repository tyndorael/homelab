#!/usr/bin/env bash
# Mount herta's SMB share data/ai/comfy/outputs on /mnt/comfy-outputs, so ComfyUI saves its images on the NAS
# (ai/compose.yaml binds COMFY_OUTPUT_DIR to /basedir/output).
# Run once on silverwolf, as your user: sudo hosts/ai-pc/host/mount-comfy-outputs.sh
# It asks for the Samba password of the Unraid user and stores it in a root-only credentials file.
# The mount is a systemd automount: if herta is down, ComfyUI fails to start instead of
# silently writing to the empty local folder.
set -euo pipefail

SRC=//192.168.50.153/data/ai/comfy/outputs
MOUNT=/mnt/comfy-outputs
CRED=/etc/samba/herta-data.cred
SMB_USER=${SMB_USER:-tyndorael}
OWNER_UID=${SUDO_UID:-1000}
OWNER_GID=${SUDO_GID:-1000}

[ "$(id -u)" -eq 0 ] || { echo "run with sudo"; exit 1; }

echo "== cifs-utils"
dpkg -s cifs-utils >/dev/null 2>&1 || { apt-get update -q && apt-get install -y -q cifs-utils; }

echo "== Credentials ($CRED)"
if [ ! -s "$CRED" ]; then
  read -r -s -p "Samba password for $SMB_USER on herta: " pw; echo
  install -d -m 700 /etc/samba
  umask 077
  printf 'username=%s\npassword=%s\n' "$SMB_USER" "$pw" > "$CRED"
  unset pw
fi
chmod 600 "$CRED"

echo "== fstab"
# Release an existing (possibly stale) mount first: on a stale CIFS mount even `mkdir -p` fails.
UNIT=$(systemd-escape -p "$MOUNT")
systemctl stop "$UNIT.automount" "$UNIT.mount" 2>/dev/null || true
while findmnt "$MOUNT" >/dev/null; do umount -l "$MOUNT" || break; done
mkdir -p "$MOUNT"
OPTS="credentials=$CRED,uid=$OWNER_UID,gid=$OWNER_GID,file_mode=0664,dir_mode=0775,vers=3.1.1,noserverino,_netdev,nofail,x-systemd.automount,x-systemd.mount-timeout=20"
# noserverino: Unraid's /mnt/user (FUSE) doesn't keep inode numbers stable, so with server inodes the
# mount root turns into "Stale file handle" after a while. Re-running the script rewrites the line.
LINE="$SRC $MOUNT cifs $OPTS 0 0"
if ! grep -qxF "$LINE" /etc/fstab; then
  cp -a /etc/fstab "/etc/fstab.bak-$(date +%Y%m%d%H%M%S)"
  grep -vE "[[:space:]]$MOUNT[[:space:]]" /etc/fstab > /etc/fstab.new || true
  echo "$LINE" >> /etc/fstab.new
  cat /etc/fstab.new > /etc/fstab && rm /etc/fstab.new
fi
systemctl daemon-reload
systemctl restart remote-fs.target

echo "== Test"
ls "$MOUNT" >/dev/null   # triggers the automount
findmnt -t cifs "$MOUNT"
sudo -u "#$OWNER_UID" sh -c "touch '$MOUNT/.write-test' && rm '$MOUNT/.write-test'"
echo "OK. COMFY_OUTPUT_DIR=$MOUNT in ai/.env; restart ComfyUI so it sees the new mount: docker restart comfyui"
