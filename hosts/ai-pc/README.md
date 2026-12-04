# AI PC — silverwolf (local AI)

Desktop with an NVIDIA RTX 3090 for local LLMs (Ollama + Open WebUI), image generation (ComfyUI) and speech-to-text (faster-whisper). It took over the name of the retired Mac mini. It used to run the whole v1 homelab (`stacks/*` in `~/Documents/Development/homelab`, tag `v1-ubuntu`); those stacks were stopped on 2026-12-02, their data is still on disk.

| | |
|---|---|
| Hostname | `silverwolf` (`silverwolf.local` via mDNS) |
| IP | `192.168.50.207` (DHCP; reservation pending) |
| Network | **Wi-Fi** `wlp6s0` (MAC `80:45:dd:75:3d:c0`) today; Ethernet `enp5s0`/`enp8s0` unplugged. Wake-on-LAN needs the cable. |
| CPU / RAM | Intel i7-11700K (8C/16T) · 32 GB (30 GiB usable) + 8 GB swap file |
| GPU | NVIDIA **RTX 3090**, 24 GB (PCIe 4.0, link x8 today; x16 possible) · driver `nvidia-driver-595-open` (CUDA 13.2) |
| Disks | `nvme1n1` Samsung 980 PRO 2 TB: OS (`/`, ext4) · `nvme0n1` Kingston FURY Renegade 2 TB: `/srv/ai` (models) |
| OS | Ubuntu 26.04 LTS (desktop), kernel 7.0, Secure Boot off · GNOME Remote Desktop (RDP 3389) |
| Docker | Engine 29.7 · Compose v5.5 · NVIDIA Container Toolkit 1.20 (`nvidia` runtime in `/etc/docker/daemon.json`) |
| User | `tyndorael` (in `docker`; `sudo` asks for a password) · repo checkout `~/homelab` |

| Stack | Port(s) | URL |
|---|---|---|
| `ai` → Open WebUI | 3080 | `https://ai.<domain>` |
| `ai` → ComfyUI | 8188 | `https://comfy.<domain>` |
| `ai` → Ollama | 11434 (`127.0.0.1` only) | used by Open WebUI as `ollama:11434` |
| `ai` → faster-whisper | 10300 (Wyoming) | Home Assistant → `192.168.50.207:10300` |
| `filebrowser` | 8090 | `https://files.<domain>` |
| `portainer-agent` | 9001 | Pi's Portainer |
| `dozzle-agent` | 7007 | Pi's Dozzle |

## SSH access
Needed before anything else: Claude and Termix reach the host over SSH with the homelab key (`~/.ssh/iono-proxmox`). Run on the PC itself (local terminal or RDP), as your normal user, not root.

**1. Install and start the SSH server**
```bash
sudo apt update && sudo apt install -y openssh-server && sudo systemctl enable --now ssh
```

**2. Add the homelab public key** (public key, safe to share):
```bash
mkdir -p ~/.ssh && chmod 700 ~/.ssh && echo 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGuOL6jcSeZCOD+Ts6wBCQs6C6NCJYGU2ajvjrJcq+oj iono-proxmox_2025-05-17' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys
```

**3. Firewall**: only if `sudo ufw status` says *active*, allow SSH from the LAN:
```bash
sudo ufw allow from 192.168.50.0/24 to any port 22 proto tcp
```

**4. Check** that SSH runs and note the user name:
```bash
systemctl is-active ssh && whoami
```

**5. Test from the Mac** (replace `<user>`):
```bash
ssh -i ~/.ssh/iono-proxmox -o BatchMode=yes <user>@192.168.50.207 hostname
```

**6. Keys only** (recommended, once step 5 works):
```bash
echo -e 'PasswordAuthentication no\nKbdInteractiveAuthentication no' | sudo tee /etc/ssh/sshd_config.d/10-keys-only.conf && sudo systemctl reload ssh
```

## Model disk
[`host/prepare-ai-disk.sh`](host/prepare-ai-disk.sh) formats the empty Kingston NVMe as ext4 (label `ai`), mounts it on `/srv/ai` (`nofail`, so a dead disk doesn't block boot) and comments out the old NFS mounts of the retired NAS `192.168.50.107`. It refuses any disk that has partitions or filesystem signatures, or holds `/`. Run it yourself (it needs `sudo`):
```bash
git clone https://github.com/tyndorael/homelab.git ~/homelab
sudo ~/homelab/hosts/ai-pc/host/prepare-ai-disk.sh /dev/nvme0n1
```

Layout: `/srv/ai/ollama` (models), `/srv/ai/comfyui/run` (code + venv, rebuildable), `/srv/ai/comfyui/basedir` (models, custom nodes, input, workflows).

## ComfyUI outputs on herta (SMB)
Generated images go to herta's share `data` → `ai/comfy/outputs` (`\\192.168.50.153\data\ai\comfy\outputs`, Unraid path `/mnt/user/data/ai/comfy/outputs`). [`host/mount-comfy-outputs.sh`](host/mount-comfy-outputs.sh) installs `cifs-utils`, asks for the Samba password of `tyndorael` (stored in `/etc/samba/herta-data.cred`, root-only), and adds a systemd **automount** on `/mnt/comfy-outputs` (`nofail`, SMB 3.1.1, `noserverino`, files owned 1000:1000). `noserverino` is required: Unraid's `/mnt/user` doesn't keep inode numbers stable, and without it the mount turns into *Stale file handle* (seen after a reboot on 2026-12-03). Re-running the script rewrites the fstab line and remounts; then `docker restart comfyui`. The ComfyUI healthcheck also lists `/basedir/output`, so a stale mount shows as *unhealthy* (Portainer/Dozzle). `ai/.env` has `COMFY_OUTPUT_DIR=/mnt/comfy-outputs`, bound to `/basedir/output`; without it ComfyUI writes to `basedir/output` locally. If herta is down, ComfyUI won't start (instead of writing to the empty mount point).
```bash
sudo ~/homelab/hosts/ai-pc/host/mount-comfy-outputs.sh
```

## AI stack
- **Ollama** keeps one model loaded (`OLLAMA_MAX_LOADED_MODELS=1`) and unloads it after `OLLAMA_KEEP_ALIVE` (10 min) so ComfyUI gets the VRAM back. Flash attention and a q8 KV cache roughly halve context memory. Models: `docker exec ollama ollama pull <model>`, `ollama list`, `ollama ps`. With 24 GB, 27–32B models in Q4 fit fully on the GPU.
- **Open WebUI**: accounts and chats were migrated from v1. Sign-ups should stay off (*Admin Panel → Settings → General*). NPM proxy host: `ai.<domain>` → `http://192.168.50.207:3080`, websockets on.
- **ComfyUI** ([mmartial/comfyui-nvidia-docker](https://github.com/mmartial/ComfyUI-Nvidia-Docker), CUDA 12.8 image, `USE_UV=true`). The first start builds the venv in `run/` (about 2 minutes). Reset to a clean install on 2026-12-02 (no models or custom nodes from v1). Get models from *Browse Templates* (it offers a Download button for missing models), the built-in Manager's *Model Manager*, `hf` (below), or `wget -c` into `basedir/models/<type>/`. Reset again: stop the container, empty `run/` and `basedir/`, start it. ComfyUI has **no login**: never port-forward it; NPM `comfy.<domain>` → `http://192.168.50.207:8188` (websockets on) is LAN/tailnet only.
- **[LoRA Manager](https://github.com/willmiao/ComfyUI-Lora-Manager)** (ComfyUI custom node, v1.3.0, git clone in `basedir/custom_nodes/`): browse and download LoRAs, checkpoints, diffusion models and embeddings from Civitai and Hugging Face at `comfy.<domain>/loras`. Settings, including the Civitai API key, are in `basedir/user/__lora_manager`. After resetting `run/`, reinstall its Python packages: `docker exec -u 1000:1000 -e HOME=/tmp -e UV_CACHE_DIR=/comfy/mnt/uv_cache comfyui /comfy/mnt/venv/bin/uv pip install --python /comfy/mnt/venv/bin/python -r /basedir/custom_nodes/ComfyUI-Lora-Manager/requirements.txt`, then `docker restart comfyui`.
- **`hf`** (Hugging Face CLI) is installed on the host, not in a container: venv in `~/.hf-cli/venv`, linked from `~/.local/bin/hf`. Install or upgrade: `python3 -m venv ~/.hf-cli/venv && ~/.hf-cli/venv/bin/pip install huggingface_hub==2.4.0 && ln -sf ~/.hf-cli/venv/bin/hf ~/.local/bin/hf` (needs the `python3-venv` apt package). It keeps the repo's subfolders, so move the file to its ComfyUI folder: `mv "$(hf download -q <repo> <path/in/repo> --local-dir /srv/ai/comfyui/hf)" /srv/ai/comfyui/basedir/models/<type>/`. Gated models need `hf auth login`.
- **faster-whisper** serves Wyoming on 10300 for Home Assistant's voice pipeline (`base` model, English, as in v1).
- Upgrade: bump the tags in `ai/compose.yaml`, then `docker compose pull && docker compose up -d` in `~/homelab/hosts/ai-pc/ai`.

## File Browser
[FileBrowser Quantum](https://github.com/gtsteffaniak/filebrowser), the maintained fork (the original File Browser was archived on 2026-09-01 with unfixed advisories). Web file manager on `/srv/ai` (source `ai`): drag files in to drop ComfyUI models (`comfyui/basedir/models/<type>/`), LoRAs or input images (`comfyui/basedir/input/`). It runs as 1000:1000, so `comfyui/` is writable and the root-owned `ollama/` is read-only; `comfyui/run` and `ollama` are browsable but not indexed for search. NPM proxy host: `files.<domain>` → `http://192.168.50.207:8090` (websockets on; *Advanced* → `client_max_body_size 0;` for multi-GB uploads). ComfyUI outputs are on herta's `data` share, not here.

Config is tracked in [`filebrowser/config/config.yaml`](filebrowser/config/config.yaml) (read-only mount, `docker restart filebrowser` after changes); the database is in `filebrowser/data/` (create it as `tyndorael` before the first `up`, or Docker makes it root-owned). The first start creates the user `admin` with a random password, logged once: `docker logs filebrowser 2>&1 | grep -i password`, then log in and change it (*Settings → Profile*).

## First start
```bash
cd ~/homelab/hosts/ai-pc
for s in ai filebrowser portainer-agent dozzle-agent; do cp $s/.env.example $s/.env; done   # then edit each .env
# portainer-agent/.env: same AGENT_SECRET as the Pi; dozzle-agent/data/certs: the Pi's cert pair
mkdir -p filebrowser/data
for s in ai filebrowser portainer-agent dozzle-agent; do (cd $s && docker compose up -d); done
```

## Power off from UpSnap
UpSnap on the Pi (`upsnap.<domain>`) can shut this PC down over SSH. Until Ethernet is connected, turning it back on needs the power button.
- The key is in `upsnap/data/ssh` on the Pi. Its line in `~/.ssh/authorized_keys` here starts with `restrict,from="192.168.50.106",command="sudo -n /usr/bin/systemctl poweroff"`, so it can only power off. **Any** connection with that key does it: don't use it to test SSH.
- The sudo rule (once, with your password):
  ```bash
  cd ~/homelab/hosts/ai-pc/host
  sudo visudo -cf upsnap-poweroff.sudoers && sudo install -m 440 -o root -g root upsnap-poweroff.sudoers /etc/sudoers.d/upsnap-poweroff
  ```
- *Shutdown command* of the device in UpSnap: `ssh -F /app/pb_data/ssh/config silverwolf`

## Wake-on-LAN
Needs Ethernet: Wi-Fi cards don't wake the PC. Once a cable is in:
1. BIOS: enable *Wake on LAN* / *Power On by PCI-E*, disable *ErP*.
2. `ethtool enp5s0 | grep Wake-on` shows `g` (NetworkManager: `nmcli connection modify <conn> 802-3-ethernet.wake-on-lan magic`).
3. Add the Ethernet MAC to UpSnap on the Pi (`upsnap.<domain>`), and a DHCP reservation for it.
