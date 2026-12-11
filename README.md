# nixos-conf

jex's NixOS machines (laptops, desktops and later servers), in one flake.

The repo uses the **dendritic pattern**. Every `.nix` file under `modules/` is a
[flake-parts](https://flake.parts) module, loaded automatically by
[import-tree](https://github.com/vic/import-tree). There is no `configuration.nix`, no
`specialArgs`, and no list of imports to maintain:

- a file adds a piece of config called an **aspect**: `flake.modules.nixos.<name>`
- a **type** (laptop, desktop, server) is an aspect that imports other aspects
- a **host** imports one type and its own hardware aspect, and that's all

Secrets (passwords, keys, IPs, Wi-Fi, internal repo lists) are encrypted with
[sops-nix](https://github.com/Mic92/sops-nix). Each machine decrypts them with its own SSH
host key, at boot.

---

## Contents

1. [Layout](#layout)
2. [How the pieces fit](#how-the-pieces-fit)
3. [Personal vs. reusable](#personal-vs-reusable)
4. [Everyday commands](#everyday-commands)
5. [Adding packages](#adding-packages)
6. [Network, firewall and DNS](#network-firewall-and-dns)
7. [Secrets](#secrets)
8. [Adding a new machine](#adding-a-new-machine)
9. [Syncthing: machines and folders](#syncthing-machines-and-folders)
10. [First-time setup (fork / new admin)](#first-time-setup-fork--new-admin)
11. [Gotchas](#gotchas)
12. [Backlog](#backlog)

---

## Layout

```
flake.nix                    inputs + mkFlake (import-tree ./modules)
.sops.yaml                   which age keys may decrypt which secret file
secrets/
  common.yaml                (encrypted) every host
  workstations.yaml          (encrypted) laptops + desktops
  servers.yaml               (encrypted) servers
  hosts/<host>.yaml          (encrypted) one host only
  _examples/                 plaintext templates: which keys each file needs
modules/
  flake/                     flake-level plumbing (not NixOS config)
    systems.nix              supported systems, enables flake.modules
    nixos-hosts.nix          configurations.nixos.<host> -> nixosConfigurations.<host>
    meta.nix                 username, repo URL, time zone (eval-time values)
    devshell.nix             `nix develop`: sops, age, ssh-to-age, mkpasswd
    nixvim.nix               nixvim package + aspect (currently not imported)
  nixos/
    base/                    aspect "base", spread over several files (every machine)
    secrets/sops.nix         sops-nix wiring + my.secrets.* paths (part of "base")
    features/                one aspect per file
    types/                   workstation, laptop, desktop, server
  hosts/<host>/
    default.nix              what the host is: type + host options
    hardware.nix             aspect host-<…>-hardware (disks, kernel modules, CPU)
  hosts/_nix-srv/            "_" prefix = ignored by import-tree (parked template)
```

## How the pieces fit

```
host nix-lap-x230-alpha
 └─ laptop ──────────── wifi, tlp, hibernation (1 h), idle (10 min + lock)
     └─ workstation ─── luks-lvm, base, dotfiles, desktop-mango, plymouth, audio, fonts,
                        gui-apps, dev-tools, containers, k8s-tools, ssh-client,
                        syncthing, idle, myrepos
         └─ base ────── nix, boot, locale, users, ssh, git, cli, maintenance, sops
```

| type        | adds                                                                                          |
|-------------|-----------------------------------------------------------------------------------------------|
| workstation | everything you sit in front of (list above)                                                   |
| laptop      | Wi-Fi profiles from sops, TLP, lid/power key → suspend-then-hibernate after 1 h, screen off + lock after 10 min |
| desktop     | NetworkManager, performance governor, screen off after 15 min, hibernation available (host enables it) |
| server      | containers, static IP from sops, Tailscale, firewall (22 only), fail2ban, nightly reboot window |

Two rules explain almost everything:

- **Adding to an existing aspect needs no import.** Every file in `base/` writes to
  `flake.modules.nixos.base`, and Nix merges them. Create the file, `git add` it, and it's live.
- **A new aspect name needs an import.** A file that defines `flake.modules.nixos.foo` does
  nothing until a type or host lists `foo` in its `imports`.

Eval-time vs. runtime: NixOS can only use sops values **at runtime**, as files under
`/run/secrets`. Anything Nix needs **while evaluating** (the login name, hostnames,
Syncthing device IDs, folder lists) is plain Nix, kept in `meta.nix` or the module itself.

## Personal vs. reusable

If you fork this repo, here's what to keep and what to replace.

**Reusable as-is (generic plumbing)**

| file(s)                                   | what it gives you                                              |
|-------------------------------------------|----------------------------------------------------------------|
| `flake.nix`, `modules/flake/*`            | dendritic setup, host builder, `meta` option, devshell        |
| `modules/nixos/secrets/sops.nix`          | sops-nix with SSH-host-key decryption, `my.secrets.{common,workstations,servers,host}` |
| `base/nix.nix`, `boot.nix`, `maintenance.nix` | flakes, GC, store optimisation, boot entry limit, journald cap, smartd, fstrim |
| `base/users.nix`, `base/ssh.nix`, `base/git.nix` | declarative users with sops passwords, key-only sshd, git identity from sops |
| `types/*`                                 | the laptop/desktop/server split                               |
| `features/hibernation.nix`, `tlp.nix`, `luks-lvm.nix`, `static-network.nix`, `tailscale.nix`, `idle.nix`, `myrepos.nix` | generic; `idle.nix` assumes a wlroots compositor, `luks-lvm.nix` assumes the disk labels below |
| `features/wifi.nix`, `ssh-client.nix`, `syncthing.nix` | reusable patterns; the network names, LAN hosts, device IDs and folders inside are personal |
| `secrets/_examples/*`                     | templates for every secret file                               |

**Personal to this setup (replace when forking)**

| what                                    | where                                                       |
|-----------------------------------------|-------------------------------------------------------------|
| username, repo URL, time zone           | `modules/flake/meta.nix`                                    |
| Danish locale + `dk` keyboard           | `base/locale.nix`                                           |
| dotfiles repo (chezmoi)                 | `features/dotfiles.nix` (`repo = …`)                        |
| desktop: mango, mangobar, greetd autologin | `features/desktop-mango.nix`, inputs in `flake.nix`      |
| app choices (Vivaldi, 1Password, TeX, k8s tools, …) | `features/gui-apps.nix`, `dev-tools.nix`, `k8s-tools.nix` |
| Wi-Fi network names (`home`, `work`)    | `features/wifi.nix` (`networks = …`)                        |
| LAN host list for `ssh <host>`          | `features/ssh-client.nix` (`lanHosts = …`)                  |
| Syncthing device IDs and folders        | `features/syncthing.nix`                                    |
| disk labels `NIXOS_{LUKS,BOOT,ROOT,HOME,SWAP}`, mapper `cryptroot`, VG `lvmroot` | `features/luks-lvm.nix`, `hosts/*/hardware.nix` (from the [LVM-on-LUKS guide](https://jadarma.github.io/blog/posts/2024/08/installing-nixos-with-flakes-and-lvm-on-luks/)) |
| age keys                                | `.sops.yaml`                                                |
| every encrypted file                    | `secrets/**/*.yaml` (useless to anyone else)                |
| hosts                                   | `modules/hosts/*`                                           |

## Everyday commands

```bash
cd ~/nixos && git pull                              # always pull before editing

sudo nixos-rebuild test   --flake .                 # try it; a reboot undoes it
sudo nixos-rebuild switch --flake .                 # make it permanent
sudo nixos-rebuild boot   --flake . && reboot       # safest for session/greetd changes

nix flake update && git commit -am "flake update"   # newer nixpkgs = security updates
sops secrets/<file>.yaml                            # edit secrets (desktop only, see below)
nix eval .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath  # does it evaluate?
```

- **Name the host explicitly** (`.#<host>`) only when the machine's current hostname
  differs from its config name, e.g. on its first switch.
- **Rollback:** pick an older generation in the boot menu.
- **Untracked files are invisible.** Flakes only see files git knows about, so after
  creating a file, `git add` it before building.
- **`test`/`switch` from inside mango can restart greetd and end your session.** Use
  `boot` + reboot, or run them from a text console (Ctrl+Alt+F3).
- **Auto-upgrade** rebuilds daily from `github:ogjex/nixos-conf`, which only picks up
  what's pushed, and only the nixpkgs version pinned in `flake.lock`. You still have to
  run `nix flake update` and push to get newer packages.

## Adding packages

Find the package name with `nix search nixpkgs <name>` or on <https://search.nixos.org>.
Unfree packages are allowed (`base/nix.nix`).

| the package should be on…         | put it in                                                   |
|-----------------------------------|-------------------------------------------------------------|
| every machine (CLI tools)         | `modules/nixos/base/cli.nix`                                |
| every workstation, GUI apps       | `modules/nixos/features/gui-apps.nix`                       |
| every workstation, dev tooling    | `modules/nixos/features/dev-tools.nix` (`k8s-tools.nix` for Kubernetes) |
| one machine only                  | that host's `modules/hosts/<host>/default.nix`              |
| a new group of things             | a new feature file + add its name to a type's `imports`     |

```nix
# in any of the files above, inside the NixOS module
environment.systemPackages = with pkgs; [ ripgrep jq ];
```

Lists from several files are combined, so a host can add packages without repeating the
shared ones. Make sure the module's first line includes `pkgs`, e.g. `{ pkgs, ... }:`.

**If NixOS has a `programs.<name>` or `services.<name>` module for it, use that instead
of a bare package.** It also sets up permissions, services and integrations. Examples:
`programs._1password-gui.enable`, `services.tailscale.enable`,
`virtualisation.docker.enable`.

A new feature looks like this:

```nix
# modules/nixos/features/media.nix
{
  flake.modules.nixos.media =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [ mpv yt-dlp ];
    };
}
```

Then add `media` to `types/workstation.nix` (or one host's `imports`) and `git add` the file.

## Network, firewall and DNS

**Firewall.** It's on for every machine (NixOS default). Opened ports today:

| port(s)                            | where it's opened                                          |
|------------------------------------|------------------------------------------------------------|
| 22/tcp (SSH)                       | `services.openssh` (default) and `types/server.nix`        |
| 22000/tcp+udp, 21027/udp (Syncthing) | `features/syncthing.nix` (`openDefaultPorts = true`)     |
| Tailscale UDP port                 | `features/tailscale.nix` (`openFirewall = true`)           |

To open something, add it in the most specific place that fits: a feature (next to the
service it belongs to), a type (all servers), or a host:

```nix
networking.firewall.allowedTCPPorts = [ 8080 ];           # lists merge across files
networking.firewall.interfaces."tailscale0".allowedTCPPorts = [ 9090 ];  # only over Tailscale
```

**Network setup**

| machines     | how                                     | where                                         |
|--------------|-----------------------------------------|-----------------------------------------------|
| desktops     | NetworkManager, DHCP                    | `types/desktop.nix`                           |
| laptops      | NetworkManager + Wi-Fi profiles whose SSIDs/passwords come from sops | `features/wifi.nix`, `secrets/workstations.yaml` (`wifi/<net>_ssid`, `wifi/<net>_psk`) |
| servers      | systemd-networkd, static IP/gateway/DNS from sops | `features/static-network.nix`, `secrets/hosts/<srv>.yaml` (`net/*`), NIC name in the host (`my.staticNetwork.interface`) |

To add a Wi-Fi network: add a name to `networks` in `wifi.nix`, then add
`wifi/<name>_ssid` and `wifi/<name>_psk` to `secrets/workstations.yaml`.

**DNS.** Nothing is pinned today. Workstations use whatever DHCP hands out, and servers
use `net/dns` from their secrets file. To pin resolvers on every workstation, add a
feature (e.g. `features/dns.nix`) and import it in `workstation`:

```nix
{
  flake.modules.nixos.dns = {
    services.resolved.enable = true;
    networking.nameservers = [ "9.9.9.9" "149.112.112.112" ];
    networking.networkmanager.dns = "systemd-resolved";
  };
}
```

**LAN names for SSH.** `ssh nix-desk-alpha` works on every workstation, because
`features/ssh-client.nix` renders a `Host` block per entry in `lanHosts`, using IPs from
`secrets/workstations.yaml` (`lan/<host>_ip`). These names only work for SSH, not
system-wide DNS.

## Secrets

Each machine decrypts with an age key derived from its `/etc/ssh/ssh_host_ed25519_key`.
You edit secrets with your **admin** age key (`~/.config/sops/age/keys.txt`), which lives
**only on the desktop** and in the password manager.

| file                     | readable by                  | contains                                                                 |
|--------------------------|------------------------------|--------------------------------------------------------------------------|
| `common.yaml`            | admin + every host           | `users/jex/hashedPassword`, `git/name`, `git/email`, `ssh/authorizedKeys` |
| `workstations.yaml`      | admin + laptops/desktops     | `wifi/*`, `lan/<host>_ip`, `syncthing/guiPassword`, `mrconfig`           |
| `servers.yaml`           | admin + servers              | `tailscale/authKey`                                                      |
| `hosts/<host>.yaml`      | admin + that host            | `users/root/hashedPassword`, `ssh/id_ed25519`, `ssh/id_ed25519_pub`, `syncthing/cert`, `syncthing/key` (workstations); `net/*` (servers) |

Templates showing the exact shape of each file are in `secrets/_examples/`.

Rules of thumb:

- **Make password hashes** with `mkpasswd -m yescrypt` and wrap them in single quotes in YAML.
- **Multi-line values** (keys, certs, `mrconfig`) use `key: |`, with every line indented
  the same. In vim, `:r <file>` inserts a file, and `>` indents a selection.
- **Check before committing.** `grep -L '^sops:' secrets/*.yaml secrets/hosts/*.yaml`
  must print nothing.
- **A missing key breaks that host's build.** The error says
  `the key '…' cannot be found`; this usually means wrong indentation.
- **Back these up in the password manager:** every host's SSH host key and the admin
  age key. With them, a machine can be reinstalled without touching `.sops.yaml`.

## Adding a new machine

Example: a new laptop `nix-lap-new`. Desktop is the same with `desktop` as its type.

### Files to change

| # | file                                              | change                                                                 |
|---|---------------------------------------------------|------------------------------------------------------------------------|
| 1 | `modules/hosts/nix-lap-new/default.nix`           | new: type, hardware aspect, hibernation device, `system.stateVersion`   |
| 2 | `modules/hosts/nix-lap-new/hardware.nix`          | new: output of `nixos-generate-config`, wrapped as an aspect           |
| 3 | `.sops.yaml`                                      | add `&host_nix-lap-new`, add it to the `common` and `workstations` rules, add a `hosts/nix-lap-new` rule |
| 4 | `secrets/hosts/nix-lap-new.yaml`                  | new, from `_examples/hosts/workstation-host.yaml`                       |
| 5 | `secrets/common.yaml`                             | add the new user SSH public key to `ssh/authorizedKeys`                |
| 6 | `modules/nixos/features/ssh-client.nix` + `secrets/workstations.yaml` | add to `lanHosts`, add `lan/nix-lap-new_ip`  |
| 7 | `modules/nixos/features/syncthing.nix`            | add its device ID to `devices` (see [Syncthing](#syncthing-machines-and-folders)) |

The attribute name in `configurations.nixos.<name>` **is** the hostname, and it must
match the secrets filename `secrets/hosts/<name>.yaml`.

### 1–2. Host files

```nix
# modules/hosts/nix-lap-new/default.nix
{ config, ... }:
{
  configurations.nixos.nix-lap-new.module = {
    imports = with config.flake.modules.nixos; [
      laptop
      host-nix-lap-new-hardware
    ];
    base.hibernation.device = "/dev/disk/by-label/NIXOS_SWAP";
    system.stateVersion = "26.05";   # the NixOS release it was FIRST installed with; never change later
  };
}
```

```nix
# modules/hosts/nix-lap-new/hardware.nix
{
  flake.modules.nixos.host-nix-lap-new-hardware =
    { config, lib, modulesPath, ... }:
    {
      imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];
      # paste the generated lines (availableKernelModules, fileSystems, swapDevices,
      # microcode). Leave out the LUKS lines; luks-lvm.nix provides them.
    };
}
```

### 3–7. Keys and secrets (on the desktop)

```bash
nix develop

# host key: generate now, store both halves in the password manager
d=$(mktemp -d); ssh-keygen -t ed25519 -N "" -C "root@nix-lap-new" -f "$d/host"
ssh-to-age < "$d/host.pub"                 # -> .sops.yaml as &host_nix-lap-new

# user key for this machine (store in password manager, add .pub to GitHub)
ssh-keygen -t ed25519 -C "jex@nix-lap-new" -f "$d/user"

# syncthing identity (prints the Device ID)
nix-shell -p syncthing --run "syncthing generate --home=$d/st"

# secrets file from the template, then fill it in
cp secrets/_examples/hosts/workstation-host.yaml secrets/hosts/nix-lap-new.yaml
sops -e -i secrets/hosts/nix-lap-new.yaml
sops secrets/hosts/nix-lap-new.yaml        # root hash, ssh/id_ed25519(+_pub), syncthing cert/key
sops updatekeys secrets/common.yaml secrets/workstations.yaml   # let the new host read them
sops secrets/common.yaml                   # add the user .pub to ssh/authorizedKeys
sops secrets/workstations.yaml             # add lan/nix-lap-new_ip

shred -u "$d"/host "$d"/user "$d"/st/*.pem   # after saving them in the password manager
git add -A
nix eval .#nixosConfigurations.nix-lap-new.config.system.build.toplevel.drvPath
git commit -m "Add nix-lap-new" && git push
```

`hardware.nix` can only be filled in from the installer (step 2 below). Commit a
placeholder first, or do this whole section after step 2.

### Install (on the new machine, from the NixOS ISO)

1. **Partition** following the LVM-on-LUKS guide, with **exactly** these labels:
   `NIXOS_LUKS`, `NIXOS_BOOT`, `NIXOS_ROOT`, `NIXOS_HOME`, `NIXOS_SWAP`, VG `lvmroot`.
   Mount everything under `/mnt`, then run `swapon`.
2. **Hardware config:** from the desktop, run
   `ssh nixos@<ip> 'sudo nixos-generate-config --root /mnt --show-hardware-config'`.
   Set a password with `passwd` on the ISO first, and add
   `-o PubkeyAuthentication=no -o UserKnownHostsFile=/dev/null` if SSH refuses.
   Paste the output into `hardware.nix`, then commit and push.
3. **Host key:** put it into `/mnt/etc/ssh/ssh_host_ed25519_key` (+ `.pub`), with
   `chmod 600` on the private half. Pasting it over SSH from the desktop with
   `sudo tee` works.
4. **Install** straight from GitHub; no clone needed:
   ```bash
   export NIX_CONFIG="experimental-features = nix-command flakes"
   sudo -E nixos-install --root /mnt --no-root-passwd --flake github:ogjex/nixos-conf#nix-lap-new
   ```
   Any `sops` errors at the end mean the host key doesn't match `.sops.yaml`. Fix that
   before rebooting, or you can't log in.
5. **Unmount and reboot:**
   ```bash
   umount -R /mnt; swapoff -a; vgchange -a n lvmroot; cryptsetup close cryptroot; reboot
   ```

On first login, chezmoi applies the dotfiles, `mr` clones the repos, and Syncthing starts.
Clone this repo with `git clone https://github.com/ogjex/nixos-conf ~/nixos`, then
`git remote set-url --push origin git@github.com:ogjex/nixos-conf.git`, so pull works
without a key and push uses SSH.

### Servers (later)

Rename `modules/hosts/_nix-srv` (remove the `_`) and use `server-host.yaml` as the
template; it holds `net/*` instead of Syncthing. Add the host to the `servers` rule in
`.sops.yaml` and create `secrets/servers.yaml` from its template. For the Debian VMs,
[nixos-anywhere](https://github.com/nix-community/nixos-anywhere) (+ disko) can replace
steps 1–5 with one command from the desktop.

## Syncthing: machines and folders

Everything is in `modules/nixos/features/syncthing.nix`. With `overrideDevices` and
`overrideFolders`, the repo is the source of truth: devices or folders added by hand in
the GUI disappear on the next restart. The GUI is at http://127.0.0.1:8384: user `jex`,
password `syncthing/guiPassword`, black theme.

**Add a machine**

1. Get its ID. For a NixOS machine, run `syncthing generate` as in
   [Adding a new machine](#adding-a-new-machine); the cert/key go into its host secrets.
   For anything else, use its GUI: **Actions → Show ID**.
2. Add it to `devices`:
   ```nix
   devices = {
     …
     nix-lap-new = "XXXXXXX-XXXXXXX-…";
   };
   ```
3. Folders **without** `hosts`/`shareWith` (e.g. `documents`) automatically include every
   device. For folders with lists, add the name to both `hosts` (it has the folder) and
   `shareWith` (it's shared with), if it should take part.
4. **Rebuild every NixOS machine** so they all learn the new device. On a non-NixOS device
   (the Debian backup VM), add the new device in its GUI and tick **Auto Accept**.

**Add a folder**

```nix
folders = {
  …
  music = {
    path = "${home}/Music";
    hosts = [ "nix-desk-alpha" ];                         # which NixOS machines have it
    shareWith = [ "backup-vm" "nix-desk-alpha" ];         # who it's shared with (self is removed)
  };
};
```

- **The folder ID is the attribute name** (`music`), unless `id = "…"` is set.
- **Set `id` when the folder already exists on another device** (e.g. the VM), so both
  sides match. You can't change a folder's ID later.
- **A typo in `hosts`/`shareWith`** fails the build with "unknown device".
- **Local versioning** is the trash can, kept 30 days. On the backup VM, set **Staggered**
  versioning in its GUI; that's what makes it a backup rather than a mirror.

## First-time setup (fork / new admin)

Only needed once, when starting from scratch.

```bash
nix develop
mkdir -p ~/.config/sops/age && age-keygen -o ~/.config/sops/age/keys.txt
age-keygen -y ~/.config/sops/age/keys.txt          # -> .sops.yaml as &admin_<you>
```

1. Replace everything in [Personal to this setup](#personal-vs-reusable): at minimum
   `meta.nix`, `.sops.yaml`, `locale.nix`, `dotfiles.nix`, `syncthing.nix`, the hosts, and
   the `secrets/` files (delete the encrypted ones; they're unreadable to you).
2. For each machine, add its host key to `.sops.yaml` (as in [Adding a new
   machine](#adding-a-new-machine)).
3. Create the shared files from the templates:
   ```bash
   mk() { [ -e "$2" ] && { echo "skip $2"; return; }
          mkdir -p "$(dirname "$2")"; cp "$1" "$2" && sops -e -i "$2"; }
   mk secrets/_examples/common.yaml       secrets/common.yaml
   mk secrets/_examples/workstations.yaml secrets/workstations.yaml
   for h in <your hosts>; do mk secrets/_examples/hosts/workstation-host.yaml secrets/hosts/$h.yaml; done
   grep -L '^sops:' secrets/*.yaml secrets/hosts/*.yaml   # must print nothing
   ```
4. Fill in the values with `sops <file>`, then commit, build and switch.

## Gotchas

- **Lock-out risk:** `users.mutableUsers = false`. If a host can't decrypt
  `users/jex/hashedPassword` (common) or `users/root/hashedPassword` (host file), there's
  no working password. Test with `nixos-rebuild test` and a login on Ctrl+Alt+F3 before
  `switch`.
- **Fresh installs need the host key in `/mnt/etc/ssh` before first boot.** Otherwise
  NixOS generates a new key and nothing decrypts.
- **`sops` on a laptop fails** with "failed to get the data key". That's expected: the
  admin key is only on the desktop.
- **Root-owned `~/.config` or `~/.ssh`** comes from tmpfiles creating parent folders. The
  syncthing and ssh-client modules now create them with the right owner first.
- **Hostname rename** breaks Chromium-based browsers' profile lock. Run
  `rm ~/.config/vivaldi/Singleton*`.
- **Apps started from a terminal with `&`** keep writing logs into that terminal. Start
  them from mango (keybind/autostart) instead.
- **`wl-copy < file.pem`** may label the clipboard as a certificate, not text. Use
  `wl-copy --type text/plain`.

## Backlog

- [ ] fix 1Password SSH agent integration so keys from 1Password work for SSH/git
- [ ] consider Home Manager for the Nix-only parts (chezmoi keeps the rest; never both for one file)
- [ ] disko + nixos-anywhere for one-command installs (laptops and the Debian VMs)
- [ ] scheduled `nix flake update` (e.g. GitHub Action) so auto-upgrade pulls security fixes
- [ ] real `hardware.nix` for nix-lap-hp-alpha (still a placeholder)
- [ ] `pictures` Syncthing folder: set `id` if it already exists on the backup VM
- [ ] DNS policy (see [DNS](#network-firewall-and-dns))
- [x] myrepos module, suspend-then-hibernate on laptops, swaylock + screen sleep, shared ssh config
