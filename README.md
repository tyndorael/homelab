# Homelab

Docker Compose definitions for a small homelab, one folder per stack, all state in local bind mounts.

> Earlier setups are preserved as git tags: `v1-proxmox` (Proxmox + Terraform + Ansible) and `v1-ubuntu` (single-host Docker stacks, the previous `main`).

## Hosts (phase 1)
| Host | Role | Stacks |
|---|---|---|
| [Raspberry Pi 4 · 8 GB · microSD](hosts/raspberry-pi/README.md) | Edge / control | `nginx-proxy-manager`, `portainer`, `homepage`, `glance`, `gatus`, `dozzle`, `termix`, `ntfy`, `upsnap`, `rustdesk`, `adguard-home`, `tailscale` + Cockpit on the host |
| [Unraid · Dell Precision 5820 · 10GbE · herta](hosts/unraid/README.md) | Storage / media / VMs | `portainer-agent`, `dozzle-agent`, `media` (Jellyfin, Navidrome, Sonarr, Radarr, Prowlarr, qBittorrent), `immich`, `changedetection`, `vaultwarden`, `backrest` + Home Assistant OS VM |
| [AI PC · RTX 3090 · Ubuntu · silverwolf](hosts/ai-pc/README.md) | Local AI | `ai` (Ollama, Open WebUI, ComfyUI, faster-whisper), `portainer-agent`, `dozzle-agent` |

```
LAN ──► Pi :443 Nginx Proxy Manager ──► Pi containers (proxy network)
                                     ├─► Unraid     <ip>:<port>
                                     └─► silverwolf <ip>:<port>
         Pi Portainer ──agent :9001──► Unraid, silverwolf
```

## Layout
```
hosts/<host>/<stack>/   compose.yaml, .env.example, local data/ + config/ (gitignored)
templates/service/      starting point for new stacks
docs/                   conventions, network/DNS, backups
scripts/backup.sh       cold backup of a stack folder
Makefile                docker compose wrapper
```

## Quick start
On each host, after cloning the repo:
```bash
cp hosts/<host>/<stack>/.env.example hosts/<host>/<stack>/.env   # fill it in
make up HOST=<host> STACK=<stack>
```
Start order: **Pi** (`make network`, NPM → Portainer → Homepage) → **Unraid** → **silverwolf**. Use the same `AGENT_SECRET` in Portainer and every agent.

Other targets: `down`, `restart`, `pull`, `update`, `logs`, `ps`, `config`, `validate`.

## Remote desktop (RustDesk)
Homelab machines are reachable with RustDesk through our own server on the Pi; no RustDesk public servers are involved. Works at home and, through Tailscale, away from home. Browser access (SSH, VNC/RDP) is in Termix.

**1. Install the RustDesk client**

| Windows | Mac |
|---|---|
| `winget install --id RustDesk.RustDesk -e` (or the installer from [rustdesk.com](https://rustdesk.com/download)) | `brew install --cask rustdesk` (or the `.dmg` from [rustdesk.com](https://rustdesk.com/download)) |

**2. Point it at our server**, in RustDesk: **⋮ (next to your ID) → Network → ID/Relay server** (Windows), or **Settings → Network → ID/Relay server** (Mac). Unlock network settings if asked.

| Field | Value |
|---|---|
| ID server | `192.168.50.106` |
| Relay server | `192.168.50.106` |
| API server | *(leave empty)* |
| Key | output of `ssh tyndorael@192.168.50.106 cat ~/homelab/hosts/raspberry-pi/rustdesk/data/id_ed25519.pub` |

Click OK. The status at the bottom should read **Ready**.

**3. Connect**: type the target's RustDesk ID in *Control Remote Desktop* → **Connect** → enter its permanent password.

**Away from home**: connect Tailscale on the client first, then use RustDesk as usual. The Pi routes `192.168.50.0/24`; on Windows/Mac the Tailscale app accepts subnet routes by default (Linux: `tailscale up --accept-routes`).

## Docs
- [Conventions & good practices](docs/conventions.md)
- [Network, DNS & TLS](docs/network.md)
- [Backups](docs/backups.md)
