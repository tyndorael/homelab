#!/bin/bash
# Rotates the ZFS snapshot that Backrest backs up appdata from: cache/appdata@backrest.
# A snapshot is crash-consistent (like pulling the power), which SQLite and Postgres recover from,
# so no container has to stop. Runs daily before the Backrest appdata plan (see backrest-snapshot.cron).
# Inside the container the snapshot is /sources/appdata-snapshots/backrest (mounted on first access).
# It first touches .backrest-stamp in the dataset; the plan's pre-backup hook refuses a snapshot
# whose stamp is old, so a failed rotation can't silently back up stale data.
# Usage: snapshot.sh [dataset]   (default cache/appdata)
set -euo pipefail

ds=${1:-cache/appdata}
snap="$ds@backrest"
mnt=$(zfs get -H -o value mountpoint "$ds")

touch "$mnt/.backrest-stamp"
if zfs list -H -t snapshot "$snap" >/dev/null 2>&1; then
  # Unmount the automounted copy first; it fails (and so does the script) while a backup is reading it.
  if mountpoint -q "$mnt/.zfs/snapshot/backrest"; then umount "$mnt/.zfs/snapshot/backrest"; fi
  zfs destroy "$snap"
fi
zfs snapshot "$snap"
echo "Snapshot $snap created ($(zfs get -H -o value referenced "$snap") referenced)"
