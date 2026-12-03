#!/bin/bash
# Hot backup of Vaultwarden: consistent SQLite snapshot (sqlite3 .backup, safe while the app runs)
# plus attachments, sends, rsa_key and config.json, as one tar.gz. Keeps the newest $KEEP archives.
# Runs as root on herta (cron: vaultwarden-backup.cron). The snapshot is taken as nobody:users so
# no root-owned -wal/-shm files ever appear next to the live database.
# Usage: backup.sh [destination]   (default /mnt/user/data/backups/vaultwarden)
# Restore: docker compose down; extract the archive; copy its files into ./data
#          (db.sqlite3 replaces the live one; delete any db.sqlite3-wal/-shm); chown -R 99:100 data; up -d.
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")"
dest=${1:-/mnt/user/data/backups/vaultwarden}
keep=${KEEP:-30}
uid=99 gid=100
ts=$(date +%Y%m%d-%H%M%S)

[ -f data/db.sqlite3 ] || { echo "no data/db.sqlite3 in $PWD" >&2; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
chown "$uid:$gid" "$tmp"
as_nobody() { setpriv --reuid="$uid" --regid="$gid" --clear-groups -- "$@"; }

as_nobody sqlite3 data/db.sqlite3 ".backup '$tmp/db.sqlite3'"
[ "$(sqlite3 "$tmp/db.sqlite3" 'PRAGMA integrity_check')" = ok ] || { echo "integrity check failed" >&2; exit 1; }
for f in rsa_key.pem config.json attachments sends; do
  [ -e "data/$f" ] && cp -a "data/$f" "$tmp/"
done

umask 077
mkdir -p "$dest"
chmod 700 "$dest"
archive="$dest/vaultwarden-$ts.tar.gz"
tar -czf "$archive.part" -C "$tmp" .
mv "$archive.part" "$archive"

ls -1t "$dest"/vaultwarden-*.tar.gz | tail -n +"$((keep + 1))" | xargs -r rm -f
echo "Backup written: $archive ($(du -h --apparent-size "$archive" | cut -f1))"
