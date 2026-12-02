#!/usr/bin/env bash
# Prepare silverwolf's second NVMe as /srv/ai (Ollama models, ComfyUI) and drop the dead NFS mounts.
# Run once on silverwolf, as your user: sudo hosts/ai-pc/host/prepare-ai-disk.sh /dev/nvme0n1
# Refuses to touch a disk that has partitions or any filesystem signature, or the disk holding /.
set -euo pipefail

DISK=${1:?usage: sudo $0 /dev/nvmeXn1}
MOUNT=/srv/ai
LABEL=ai
OWNER=${SUDO_UID:-1000}:${SUDO_GID:-1000}

[ "$(id -u)" -eq 0 ] || { echo "run with sudo"; exit 1; }
[ -b "$DISK" ] || { echo "$DISK is not a block device"; exit 1; }

root_disk=$(lsblk -no PKNAME "$(findmnt -no SOURCE /)")
[ "/dev/$root_disk" != "$DISK" ] || { echo "$DISK holds /; refusing"; exit 1; }
if [ -n "$(lsblk -no NAME "$DISK" | tail -n +2)" ] || [ -n "$(wipefs -n "$DISK")" ]; then
  echo "$DISK has partitions or signatures; refusing. Inspect with: lsblk -f $DISK; wipefs -n $DISK"; exit 1
fi

echo "== Formatting $DISK ($(lsblk -dno SIZE,MODEL "$DISK")) as ext4, label '$LABEL'"
parted -s "$DISK" mklabel gpt mkpart "$LABEL" ext4 0% 100%
udevadm settle
PART=$(lsblk -lnpo NAME "$DISK" | tail -1)
mkfs.ext4 -q -L "$LABEL" -m 0 "$PART"   # -m 0: no root-reserved blocks on a data-only disk
UUID=$(blkid -s UUID -o value "$PART")

echo "== fstab"
cp -a /etc/fstab "/etc/fstab.bak-$(date +%Y%m%d%H%M%S)"
sed -i -E 's|^([^#].*[[:space:]]nfs[[:space:]].*)$|# removed (NAS 192.168.50.107 is gone): \1|' /etc/fstab
grep -q "UUID=$UUID" /etc/fstab || echo "UUID=$UUID $MOUNT ext4 defaults,noatime,nofail 0 2" >> /etc/fstab
systemctl daemon-reload

echo "== Mount"
for m in /mnt/media /mnt/music /mnt/downloads; do mountpoint -q "$m" && umount -l "$m" || true; done
mkdir -p "$MOUNT"
mount "$MOUNT"
mkdir -p "$MOUNT"/{ollama,comfyui/run,comfyui/basedir}
chown -R "$OWNER" "$MOUNT"/comfyui
findmnt "$MOUNT"
df -h "$MOUNT"
echo "OK"
