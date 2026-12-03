#!/bin/bash
# Off-site copy of the Vaultwarden backups with rclone (runs after backup.sh, see vaultwarden-backup.cron).
# `rclone copy --immutable` only uploads new archives and never deletes or overwrites anything remotely,
# so the remote keeps every daily archive (a few KB each). Works with any rclone remote (Google Drive today).
# Target: OFFSITE_TARGET in ./.env (e.g. gdrive:homelab-backups/vaultwarden); empty = skip.
# The remote is defined in /boot/config/rclone/rclone.conf (on the flash: /root is RAM on Unraid).
# Usage: offsite.sh [source]   (default /mnt/user/data/backups/vaultwarden)
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")"
src=${1:-/mnt/user/data/backups/vaultwarden}
conf=${RCLONE_CONFIG:-/boot/config/rclone/rclone.conf}
target=$(sed -n 's/^OFFSITE_TARGET=//p' .env 2>/dev/null | tr -d "\"'")

if [ -z "$target" ]; then echo "OFFSITE_TARGET not set in .env, skipping off-site copy"; exit 0; fi
[ -f "$conf" ] || { echo "rclone config $conf missing" >&2; exit 1; }

rc() { rclone --config "$conf" --include 'vaultwarden-*.tar.gz' "$@"; }
rc copy "$src" "$target" --immutable --stats-one-line -v 2>&1 | grep -v '^$' || true
# Every local archive must exist remotely with the same hash, otherwise fail (shows in the syslog).
rc check "$src" "$target" --one-way
echo "Off-site copy OK: $(ls "$src"/vaultwarden-*.tar.gz | wc -l) archive(s) present in $target"
