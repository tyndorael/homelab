# AI PC — silverwolf (local AI)

Desktop with an NVIDIA RTX 4090 for local LLMs (Ollama, Open WebUI) and image generation (ComfyUI). Replaces the Mac mini under the same name.

| | |
|---|---|
| Hostname | `silverwolf` (`silverwolf.local` via mDNS) |
| IP | `192.168.50.207` (DHCP; reservation pending) |
| MAC | `80:45:dd:75:3d:c0` (Wake-on-LAN through UpSnap on the Pi) |
| OS | Ubuntu (desktop, GNOME Remote Desktop on RDP 3389) |
| GPU | NVIDIA RTX 4090, 24 GB |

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

## Next
- Validate the base: NVIDIA driver (`nvidia-smi`), Docker + NVIDIA Container Toolkit, disk, RAM, Wake-on-LAN on the NIC.
- Stacks planned in this folder: `ollama`, `open-webui` (`ai.<domain>`), `comfyui`.
