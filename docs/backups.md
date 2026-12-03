# Backups

Follow 3-2-1: three copies, two different media, one off-site.

## What to back up
| Item | Where | Why |
|---|---|---|
| This repo | GitHub | compose files, tracked config, docs |
| `.env` files | password manager / encrypted copy | secrets are not in git |
| `hosts/*/*/data`, `config`, `letsencrypt` | stack folders | app state |
| Media library | Unraid array (parity is **not** a backup) | replaceable vs. irreplaceable — decide per share |

## How
- **Pi / silverwolf**: `scripts/backup.sh <host> <stack> <dest>` stops the stack, archives its folder and restarts it (keeps the 7 newest). Point `<dest>` at an Unraid share and schedule it with cron, e.g.:
  ```cron
  30 3 * * * cd ~/homelab && scripts/backup.sh raspberry-pi portainer /mnt/backups/pi >> /tmp/backup.log 2>&1
  ```
- **Vaultwarden** (herta): its own daily hot backup, `hosts/unraid/vaultwarden/backup.sh` → `/mnt/user/data/backups/vaultwarden`, copied off-site to Google Drive by `offsite.sh` (see the [Unraid README](../hosts/unraid/README.md#password-manager-vaultwarden)).
- **Unraid**: [Backrest](../hosts/unraid/README.md#backups-backrest) (restic) backs up `/mnt/user/appdata` (including `homelab/` with every `.env`) from a nightly ZFS snapshot to a local repo on the array and to Google Drive, plus Immich's originals and DB dumps to Google Drive. `docs/` (484 GB) has no off-site copy yet: Drive has 15 GB, so it needs B2 or a bigger plan.

## Restore
1. Clone the repo, restore `.env`.
2. Extract the archive into `hosts/<host>/` (it contains the stack folder).
3. `make up HOST=<host> STACK=<stack>`.

Test a restore at least once — an untested backup isn't a backup.
