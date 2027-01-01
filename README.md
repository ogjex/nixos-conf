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
[sops-nix](https://github.com/Mic92/sops-nix). Each machine decrypts them with its own
post-quantum age key, at boot.

---

## Contents

1. [Layout](#layout)
2. [How the pieces fit](#how-the-pieces-fit)
3. [Personal vs. reusable](#personal-vs-reusable)
4. [Everyday commands](#everyday-commands)
5. [Adding packages](#adding-packages)
6. [Network, firewall and DNS](#network-firewall-and-dns)
7. [Secrets](#secrets)
8. [SSH keys and the password manager](#ssh-keys-and-the-password-manager)
9. [Adding a new machine](#adding-a-new-machine)
   ([reinstalling](#reinstalling-a-machine-thats-already-here), [WireGuard](#wireguard-to-the-management-vlan),
   [by hand](#without-disko-by-hand), [servers](#servers))
10. [Syncthing: machines and folders](#syncthing-machines-and-folders)
11. [First-time setup (fork / new admin)](#first-time-setup-fork--new-admin)
12. [Gotchas](#gotchas)
13. [Backlog](#backlog)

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
    disko/                   disk layouts for installs with disko / nixos-anywhere
  hosts/<host>/
    default.nix              what the host is: type + disk layout + host options
    hardware.nix             aspect host-<…>-hardware (kernel modules, CPU; disks if hand-installed)
    _hardware-configuration.nix   generated at install time (disko hosts), imported by hardware.nix
  hosts/_nix-srv/            "_" prefix = ignored by import-tree (parked template)
```

## How the pieces fit

```
host nix-lap-hp-alpha
 ├─ disk-workstation ── disko: ESP | LUKS → LVM (swap | root | home)
 └─ laptop ──────────── wifi, tlp, battery, hibernation (1 h), idle (10 min + lock)
     └─ workstation ─── base, dotfiles, dark-mode, desktop-mango, plymouth, audio, fonts,
                        gui-apps, notifications, dev-tools, containers, k8s-tools,
                        ssh-client, syncthing, idle, myrepos, tailscale
         └─ base ────── nix, boot, locale, users, ssh, git, cli, maintenance, sops
```

| type        | adds                                                                                          |
|-------------|-----------------------------------------------------------------------------------------------|
| workstation | everything you sit in front of (list above)                                                   |
| laptop      | Wi-Fi profiles from sops, TLP, lid → suspend-then-hibernate after 1 h, screen off + lock after 10 min, battery warnings at 25 % / 15 % and hibernate at 10 % |
| desktop     | NetworkManager, performance governor, screen off after 15 min, hibernation available (host enables it), optical ripping |
| server      | containers, static IP from sops, Tailscale, firewall (22 only), fail2ban, nightly reboot window |

**The disk layout is chosen per host**, not by the type:

| disk module        | for                                             | layout                                                      |
|--------------------|-------------------------------------------------|-------------------------------------------------------------|
| `luks-lvm`         | machines partitioned by hand (nix-desk-alpha, nix-lap-x230-alpha) | finds the partitions by label (`NIXOS_*`)      |
| `disk-workstation` | laptops/desktops installed with disko           | ESP 1G, LUKS `cryptroot` → LVM `lvmroot`: swap, root, home (rest) |
| `disk-server`      | servers and k3s nodes installed with disko      | ESP 1G, root; optionally root 49G + LVM for Longhorn        |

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
| `modules/nixos/secrets/sops.nix`          | sops-nix with a post-quantum age key per host, `my.secrets.{common,workstations,servers,host}` |
| `base/nix.nix`, `boot.nix`, `maintenance.nix` | flakes, GC, store optimisation, boot entry limit, journald cap, smartd, fstrim |
| `base/users.nix`, `base/ssh.nix`, `base/git.nix` | declarative users with sops passwords, key-only sshd, git identity from sops |
| `types/*`                                 | the laptop/desktop/server split                               |
| `features/hibernation.nix`, `tlp.nix`, `battery.nix`, `notifications.nix`, `luks-lvm.nix`, `static-network.nix`, `tailscale.nix`, `idle.nix`, `myrepos.nix`, `wireguard-mgmt.nix` | generic; `idle.nix` assumes a wlroots compositor, `luks-lvm.nix` assumes the disk labels below |
| `modules/nixos/disko/*`                   | disk layouts for one-command installs; sizes set per host     |
| `features/wifi.nix`, `ssh-client.nix`, `syncthing.nix` | reusable patterns; the network names, LAN hosts, device IDs and folders inside are personal |
| `secrets/_examples/*`                     | templates for every secret file                               |

**Personal to this setup (replace when forking)**

| what                                    | where                                                       |
|-----------------------------------------|-------------------------------------------------------------|
| username, repo URL, time zone, SSH agent socket of the password manager | `modules/flake/meta.nix`         |
| Danish locale + `dk` keyboard           | `base/locale.nix`                                           |
| dotfiles repo (chezmoi)                 | `features/dotfiles.nix` (`httpsRepo`, `sshRepo`)            |
| Forgejo host key                        | `features/myrepos.nix`                                      |
| desktop: mango, mangobar, greetd autologin | `features/desktop-mango.nix`, inputs in `flake.nix`      |
| app choices (Vivaldi, 1Password, TeX, k8s tools, MakeMKV, …) | `features/gui-apps.nix`, `dev-tools.nix`, `k8s-tools.nix`, `optical-ripping.nix` |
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

Each machine decrypts with its own post-quantum age key, `/var/lib/sops-nix/key.txt`
(public half: `key.pub` next to it). All recipients in `.sops.yaml` start with `age1pq1`;
one classic `age1…` key on a file undoes the protection. `scripts/sops-pq.sh check` tells.

You edit secrets with your **admin** age key (`~/.config/sops/age/keys.txt`), which lives
**only on the desktop** and in the password manager.

| file                     | readable by                  | contains                                                                 |
|--------------------------|------------------------------|--------------------------------------------------------------------------|
| `common.yaml`            | admin + every host           | `users/jex/hashedPassword`, `git/name`, `git/email`, `ssh/authorizedKeys` |
| `workstations.yaml`      | admin + laptops/desktops     | `wifi/*`, `lan/<host>_ip`, `syncthing/guiPassword`, `chezmoi/ageKey`     |
| `servers.yaml`           | admin + servers              | `tailscale/authKey`                                                      |
| `hosts/<host>.yaml`      | admin + that host            | `users/root/hashedPassword`, `ssh/id_ed25519_pub` (public only), `syncthing/cert`, `syncthing/key`, optionally `wireguard/*` (workstations); `net/*` (servers) |

Templates showing the exact shape of each file are in `secrets/_examples/`.

Rules of thumb:

- **Make password hashes** with `mkpasswd -m yescrypt` and wrap them in single quotes in YAML.
- **Multi-line values** (certs, keys) use `key: |`, with every line indented
  the same. In vim, `:r <file>` inserts a file, and `>` indents a selection.
- **Check before committing.** `grep -L '^sops:' secrets/*.yaml secrets/hosts/*.yaml`
  must print nothing.
- **A missing key breaks that host's build.** The error says
  `the key '…' cannot be found`; this usually means wrong indentation.
- **Back these up in the password manager:** every host's `/var/lib/sops-nix/key.txt` and the
  admin age key. With them, a machine can be reinstalled without touching `.sops.yaml`.

## SSH keys and the password manager

Private user keys never touch the disk: each machine has its own passphrase-protected key
as an **SSH Key item in 1Password**, served by 1Password's SSH agent.

- **Agent socket:** `sshAgentSocket` in `modules/flake/meta.nix` (`.1password/agent.sock`).
  The SSH config (`IdentityAgent`), `SSH_AUTH_SOCK` and the `mr` clone trigger all follow
  it. Switching to Bitwarden/Vaultwarden = change it to `.bitwarden-ssh-agent.sock`.
  Don't set `IdentityAgent` in `~/.ssh/config` as well.
- **Which key:** the host file holds only the machine's **public** key
  (`ssh/id_ed25519_pub`), linked to `~/.ssh/id_ed25519.pub`. SSH is told
  `IdentityFile <that .pub>` + `IdentitiesOnly yes`, so it asks the agent for exactly that key.
  The value must be **one plain line**, `ssh-ed25519 AAAA… comment`, with nothing in front.
  Otherwise SSH silently can't read it (`ssh -v` shows `identity file … type -1`).
- **Register each machine's public key** on GitHub, in Forgejo, and in
  `secrets/common.yaml` → `ssh/authorizedKeys` (who may log in to your machines).
- **First login on a new machine** needs no key: chezmoi clones the public dotfiles repo
  over HTTPS and then switches its remote to SSH. `mr` clones your repos only once the
  password manager's agent socket appears (1Password started, SSH agent on), and
  1Password asks you to approve.
- **Host keys** (`/etc/ssh/ssh_host_ed25519_key`) are something else: they only identify
  the machine to SSH clients. NixOS makes one by itself; no backup needed.

## Adding a new machine

One command from the desktop turns a blank (or old) computer into a finished machine:
encrypted disk, desktop, dotfiles, Wi-Fi and passwords included.

- **disko** partitions and formats the disk from the host's config
- **nixos-anywhere** logs in to the installer over SSH, runs disko, copies the machine key
  over and installs

The example is a laptop, `nix-lap-new`. For a desktop, use `desktop` as its type; for
servers, see [Servers](#servers). Installing a machine that's already in the repo? See
[Reinstalling](#reinstalling-a-machine-thats-already-here).

**Where to run things:** everything below runs on the **desktop** (it has the admin key),
except the few commands marked *new machine*. Use **one terminal window** throughout:
`$h`, `$f` and `$d` are only remembered there.

```
0. back up the old system   (if there is one)
1. host files               what the machine is
2. keys and secrets         so it can decrypt its passwords at first boot
3. boot the installer       new machine: IP, disk name, RAM
4. check                    right disk, right key, evaluates
5. install                  one command, erases the disk
6. after the first boot     clean up, commit, 1Password, WireGuard
```

### Files involved

| # | file                                              | change                                                                 |
|---|---------------------------------------------------|------------------------------------------------------------------------|
| 1 | `modules/hosts/nix-lap-new/default.nix`           | new: type, `disk-workstation`, `my.disk.*`, `system.stateVersion`       |
| 2 | `modules/hosts/nix-lap-new/hardware.nix`          | new: small wrapper that imports `_hardware-configuration.nix`           |
| 3 | `modules/hosts/nix-lap-new/_hardware-configuration.nix` | new: `{ }` for now, nixos-anywhere fills it in                   |
| 4 | `.sops.yaml`                                      | add `&host_nix-lap-new`, add it to the `common` and `workstations` rules, add a `hosts/nix-lap-new` rule |
| 5 | `secrets/hosts/nix-lap-new.yaml`                  | new, from `_examples/hosts/workstation-host.yaml`                       |
| 6 | `secrets/common.yaml`                             | add the machine's public SSH key to `ssh/authorizedKeys`               |
| 7 | `features/ssh-client.nix` + `secrets/workstations.yaml` | add to `lanHosts`, add `lan/nix-lap-new_ip`                      |
| 8 | `features/syncthing.nix`                          | add its device ID to `devices` (see [Syncthing](#syncthing-machines-and-folders)) |

The attribute name in `configurations.nixos.<name>` **is** the hostname, and it must
match the secrets filename `secrets/hosts/<name>.yaml`.

### 0. Back up the old system

The install erases the **whole disk**. If the machine is in use today, save first:

- `/home`: documents, git repos with unpushed work, SSH/GPG keys that aren't in 1Password
- containers, see below

**Docker** (on the old system). Dump databases while they're running, then stop
everything before copying files:

```bash
mkdir -p ~/backup
docker inspect $(docker ps -aq) > ~/backup/containers.json      # may contain passwords
# where does each container really keep its data?
docker inspect -f '{{.Name}}  {{range .Mounts}}{{.Source}} {{end}}' $(docker ps -aq)

for c in $(docker ps --format '{{.Names}}'); do                 # every running Postgres
  docker exec "$c" sh -c 'command -v pg_dumpall' >/dev/null 2>&1 || continue
  docker exec "$c" sh -c 'pg_dumpall -U "${POSTGRES_USER:-postgres}"' > ~/backup/$c.sql \
    && echo "$c ok" || echo "$c FAILED"
done
tail -qn 3 ~/backup/*.sql | grep complete                       # one line per database

docker stop $(docker ps -q)
sudo tar czpf ~/backup/opt.tar.gz --numeric-owner /opt          # compose folders, if they're there
sudo tar czpf ~/backup/volumes.tar.gz --numeric-owner /var/lib/docker/volumes
sudo chown $USER ~/backup/*
```

Stopped containers aren't dumped: start their database first if you need the data. Copy
the folder to another machine and compare `sha256sum *` on both sides before going on.

### 1. Host files

```bash
cd ~/nixos && git pull
h=nix-lap-new
f=modules/hosts/$h/_hardware-configuration.nix
mkdir -p modules/hosts/$h && echo '{ }' > $f      # placeholder, filled in during the install
```

```nix
# modules/hosts/nix-lap-new/default.nix
{ config, ... }:
{
  configurations.nixos.nix-lap-new.module = {
    imports = with config.flake.modules.nixos; [
      laptop
      disk-workstation
      host-nix-lap-new-hardware
      # wireguard-mgmt              # step 6: needs its own values in the secrets file first
    ];

    my.disk = {
      device = "/dev/nvme0n1";      # the whole disk (sda, not sda1); see step 3
      # disk >= 512 GB: defaults (root 100G, swap 64G)
      # disk <  512 GB:
      # rootSize = "80G";
      # swapSize = "16G";           # = installed RAM, so hibernation fits
    };

    system.stateVersion = "27.05";  # the NixOS release it was FIRST installed with; never change later
  };
}
```

```nix
# modules/hosts/nix-lap-new/hardware.nix
{
  flake.modules.nixos.host-nix-lap-new-hardware =
    { lib, modulesPath, ... }:
    {
      imports =
        [ (modulesPath + "/installer/scan/not-detected.nix") ]
        ++ lib.optional (builtins.pathExists ./_hardware-configuration.nix) ./_hardware-configuration.nix;
      nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
      hardware.enableRedistributableFirmware = true;
    };
}
```

The `_` in `_hardware-configuration.nix` keeps import-tree from loading the generated file
as a flake-parts module. `hardware.nix` imports it instead.

### 2. Keys and secrets

**Machine key** (age, post-quantum), laid out the way nixos-anywhere copies it:

```bash
d=$(mktemp -d); chmod 755 "$d"; install -d -m 755 "$d/var" "$d/var/lib" "$d/var/lib/sops-nix"
age-keygen -pq -o "$d/var/lib/sops-nix/key.txt"
age-keygen -y "$d/var/lib/sops-nix/key.txt"
```

Put the (very long) `age1pq1…` line in `.sops.yaml` as `&host_nix-lap-new`, and add the
host to the rules (row 4 in the table). Save the file in 1Password, as a secure note:

```bash
cat "$d/var/lib/sops-nix/key.txt"
```

Only copy this key into `$d`. Everything in that folder ends up on the new machine.

**User key:** in 1Password, New Item → SSH Key → Generate, named after the machine. Add
its public key on GitHub and in Forgejo, and use it below.

**Syncthing identity,** in a folder of its own:

```bash
st=$(mktemp -d)
nix-shell -p syncthing --run "syncthing generate --home=$st"     # prints the Device ID
```

**Secrets file** from the template, then fill it in:

```bash
cp secrets/_examples/hosts/workstation-host.yaml secrets/hosts/$h.yaml
sops -e -i secrets/hosts/$h.yaml
sops secrets/hosts/$h.yaml            # root hash, ssh/id_ed25519_pub, syncthing cert/key
sops updatekeys -y secrets/common.yaml
sops updatekeys -y secrets/workstations.yaml
sops secrets/common.yaml              # add the public key to ssh/authorizedKeys
sops secrets/workstations.yaml        # add lan/nix-lap-new_ip
shred -u "$st"/*.pem; rm -rf "$st"
```

### 3. Boot the installer (*new machine*)

Turn **Secure Boot off** in the BIOS, plug in a network cable, and start the NixOS
installer from one of these:

| how           | notes                                                                            |
|---------------|----------------------------------------------------------------------------------|
| network (PXE) | choose IPv4. A message that flashes by and returns to the boot menu usually means Secure Boot is on, or the DHCP boot file doesn't match UEFI/Legacy |
| USB stick     | the stick may show up as `sda`, and the internal disk as something else           |
| the old Linux | no installer needed: nixos-anywhere can start one from a running Linux with SSH, passwordless `sudo` and about 1.5 GB RAM |

```bash
passwd                                     # temporary password, for step 5
ip -br a                                   # the IP
lsblk -o NAME,SIZE,TYPE,MODEL,TRAN         # TYPE "disk"; TRAN "usb" = the stick, not that one
free -h                                    # RAM = swapSize on small disks
```

Put the disk, and the sizes if it's under 512 GB, in `my.disk` in `default.nix`.

### 4. Check before you erase anything

```bash
git add -A                                 # flakes don't see untracked files
nix eval .#nixosConfigurations.$h.config.disko.devices.disk.main.device            # the right disk?
nix eval .#nixosConfigurations.$h.config.system.build.toplevel.drvPath             # evaluates?

# can the new host read its secrets? every file must say 1
a=$(age-keygen -y "$d/var/lib/sops-nix/key.txt")
grep -c "$a" .sops.yaml secrets/common.yaml secrets/workstations.yaml secrets/hosts/$h.yaml
grep -L '^sops:' secrets/*.yaml secrets/hosts/*.yaml                               # must print nothing
```

**A `0` means you couldn't log in after the install.** Fix `.sops.yaml` and run
`sops updatekeys` on that file first.

### 5. Install

```bash
read -rs pw && printf '%s' "$pw" > /tmp/disk.key; unset pw      # LUKS passphrase, typed at every boot
ssh-copy-id -f -i ~/.ssh/id_ed25519.pub -o UserKnownHostsFile=/dev/null nixos@<ip>

nix run github:nix-community/nixos-anywhere -- \
  --flake .#$h --target-host nixos@<ip> \
  --generate-hardware-config nixos-generate-config $f \
  --extra-files "$d" --disk-encryption-keys /tmp/disk.key /tmp/disk.key
```

This **erases the disk**, partitions it, writes the hardware config into the repo, copies
the machine key and installs. The machine then reboots by itself; pull out the USB stick.
Errors about `sops` or `secrets` at the end mean the machine key doesn't match step 4.

### 6. After the first boot

*New machine:* type the disk passphrase, wait for mango, then:

```bash
sudo ls /run/secrets                          # your password works, secrets are decrypted
findmnt /home                                 # its own volume
systemctl --failed; systemctl --user --failed # nothing listed
```

**mango complains about a missing config?** On the very first login it can start before
chezmoi has fetched the dotfiles. Reload with Super+R, or log out and in.

*Desktop,* only once that works, and with the machine key saved in 1Password:

```bash
shred -u /tmp/disk.key "$d/var/lib/sops-nix/key.txt"; rm -rf "$d"
git add -A && git commit -m "Add $h" && git push
```

Push soon: auto-upgrade builds from GitHub. Then:

- **1Password** on the new machine: sign in and turn on its SSH agent (Settings →
  Developer). `mr` then clones your repos.
- **This repo:** `git clone https://github.com/ogjex/nixos-conf ~/nixos`, then
  `git -C ~/nixos remote set-url --push origin git@github.com:ogjex/nixos-conf.git`.
- **Syncthing:** rebuild the other machines, so they learn the new device.
- **Tailscale:** `sudo tailscale up --accept-routes`, once.
- **Management VLAN:** see [WireGuard](#wireguard-to-the-management-vlan).

### Reinstalling a machine that's already here

Same steps, minus the ones that are done: skip 1, and in 2 only the machine key matters.

- **Machine key in 1Password:** put it in `$d/var/lib/sops-nix/key.txt` and run
  `chmod 600` on it. Nothing changes in `.sops.yaml`.
- **Machine key lost:** make a new one as in step 2, then swap it in:
  ```bash
  new=$(age-keygen -y "$d/var/lib/sops-nix/key.txt")
  sed -i "s/\(&host_$h \).*/\1$new/" .sops.yaml
  for s in secrets/common.yaml secrets/workstations.yaml secrets/hosts/$h.yaml; do
    sops updatekeys -y $s
  done
  ```

Set `h`, `f` and `d` as above, and always run the checks in step 4. For a machine that was
installed by hand, first replace `luks-lvm` with `disk-workstation` + `my.disk`, and
`hardware.nix` with the wrapper from step 1.

### WireGuard to the management VLAN

`features/wireguard-mgmt.nix` gives a machine two tunnels to the firewall, with the same
keys. Starting one stops the other, and neither starts by itself:

| tunnel                | when     | calls                                      |
|-----------------------|----------|--------------------------------------------|
| `wg-quick-mgmt-home`  | at home  | the firewall's LAN address                 |
| `wg-quick-mgmt-away`  | elsewhere | the firewall's Tailscale address (Tailscale must be on) |

1. **Key pair,** once per machine: `umask 077; wg genkey | tee /tmp/k | wg pubkey`
2. **Firewall:** add a peer with that public key, a pre-shared key and the machine's own
   tunnel IP (`/32`) as Allowed IPs. Leave the endpoint empty.
3. **Secrets:** `sops secrets/hosts/<host>.yaml`, all seven values, then `shred -u /tmp/k`:
   ```yaml
   wireguard:
     privateKey: …
     presharedKey: …
     serverPublicKey: …
     address: <tunnel IP>/32
     allowedIPs: <management network>/24
     endpointHome: <firewall LAN IP>:51820         # one address, no /24
     endpointAway: <firewall Tailscale IP>:51820
   ```
4. **Import** `wireguard-mgmt` in the host's `default.nix`, commit, push, rebuild.
5. **Test:** `sudo systemctl start wg-quick-mgmt-home && sudo wg show`

No "latest handshake" means it isn't connected, usually because of a wrong key: compare
`sudo wg show mgmt-home public-key` with the peer in the firewall. Firewall rules for the
machines behind it only matter once there's a handshake.

### Without disko (by hand)

The older route, used for nix-desk-alpha and nix-lap-x230-alpha. Partition with the
[LVM-on-LUKS guide](https://jadarma.github.io/blog/posts/2024/08/installing-nixos-with-flakes-and-lvm-on-luks/),
using exactly the labels `NIXOS_LUKS`, `NIXOS_BOOT`, `NIXOS_ROOT`, `NIXOS_HOME`, `NIXOS_SWAP`
and VG `lvmroot`. Import `luks-lvm` instead of `disk-workstation`, and put the full
`nixos-generate-config --root /mnt --show-hardware-config` output (minus the LUKS lines)
into `hardware.nix`. Restore the machine key to `/mnt/var/lib/sops-nix/key.txt`, then run:

```bash
export NIX_CONFIG="experimental-features = nix-command flakes"
sudo -E nixos-install --root /mnt --no-root-passwd --flake github:ogjex/nixos-conf#<host>
```

### Servers

Servers use `disk-server`: no encryption, so they boot unattended, and no swap.

| layout              | host settings                                                | result |
|---------------------|--------------------------------------------------------------|--------|
| small (50 GB)       | `my.disk.device = "/dev/sda";`                               | ESP 1G, root on the rest |
| Longhorn, 1 disk    | `my.disk = { device = "/dev/sda"; longhorn.enable = true; };` | ESP 1G, root 49G, LVM → `/var/lib/longhorn` |
| Longhorn, 2 disks   | `+ longhorn.extraDevice = "/dev/sdb";`                       | + second disk → `/var/lib/longhorn-2` |

Each Longhorn path is a separate Longhorn disk: add `/var/lib/longhorn-2` as a disk in the
Longhorn UI. The LVM underneath allows growing a volume later
(`lvextend -l +100%FREE …` + `resize2fs`).

```nix
configurations.nixos.k3s-w-new.module = {
  imports = with config.flake.modules.nixos; [ server disk-server host-k3s-w-new-hardware ];
  my.disk = { device = "/dev/sda"; longhorn.enable = true; };
  my.staticNetwork.interface = "en*";
  system.stateVersion = "26.11";
};
```

For servers, also:

- use `_examples/hosts/server-host.yaml`, which holds `net/*` instead of Syncthing
- add the host to the `servers` rule in `.sops.yaml`
- create `secrets/servers.yaml` from its template once

`_nix-srv` (with the `_`) is a parked example.

**Replacing a Debian VM:** nixos-anywhere can install over a running Linux via SSH. It
boots a temporary installer in memory (kexec), so no ISO is needed; the VM needs about
1.5 GB RAM for that step. The hardware config is generated after that boot, so start with
an empty, git-tracked placeholder that nixos-anywhere overwrites (a tracked file's
current contents are what the flake sees):

```bash
f=modules/hosts/<host>/_hardware-configuration.nix
echo '{ }' > "$f" && git add "$f"
nix run github:nix-community/nixos-anywhere -- \
  --flake .#<host> --target-host root@<vm> --extra-files "$d" \
  --generate-hardware-config nixos-generate-config "$f"
git add -A && git commit -m "Add <host>" && git push
```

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
mkdir -p ~/.config/sops/age && age-keygen -pq -o ~/.config/sops/age/keys.txt
age-keygen -y ~/.config/sops/age/keys.txt          # -> .sops.yaml as &admin_<you>
```

1. Replace everything in [Personal to this setup](#personal-vs-reusable): at minimum
   `meta.nix`, `.sops.yaml`, `locale.nix`, `dotfiles.nix`, `syncthing.nix`, the hosts, and
   the `secrets/` files (delete the encrypted ones; they're unreadable to you).
2. For each machine, add its age key to `.sops.yaml` (as in [Adding a new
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
- **Fresh installs need the machine key before first boot:** `--extra-files` with
  nixos-anywhere, or `/mnt/var/lib/sops-nix` by hand. Otherwise NixOS generates a new key and
  nothing decrypts.
- **Generated files must be in git before building:** a new `_hardware-configuration.nix`
  that isn't `git add`ed is invisible to the flake, and the install silently lacks it.
- **Importing a feature before its secrets exist breaks the build,** e.g. `wireguard-mgmt`
  without `wireguard:` in the host's file. Add the values first, then the import.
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
- **`Permission denied (publickey)` with "UNPROTECTED PRIVATE KEY FILE":** the agent
  doesn't have the key named in `ssh/id_ed25519_pub`. That means 1Password isn't running,
  its SSH agent is off, or the public key line in the host file is wrong. Check with
  `ssh -v -T git@github.com 2>&1 | grep -iE 'identity file|will attempt'`.
- **A rebuild hangs at "reloading user units":** a user service is still starting.
  `systemctl --user list-jobs` shows which one.

## Backlog

- [ ] consider Home Manager for the Nix-only parts (chezmoi keeps the rest; never both for one file)
- [ ] WireGuard to the management VLAN on nix-lap-hp-alpha
- [ ] migrate the Debian VMs / k3s nodes (disk-server)
- [ ] Forgejo host key in `features/myrepos.nix` (once the firewall lets laptops through)
- [ ] scheduled `nix flake update` (e.g. GitHub Action) so auto-upgrade pulls security fixes
- [ ] `pictures` Syncthing folder: set `id` if it already exists on the backup VM
- [ ] DNS policy (see [DNS](#network-firewall-and-dns))
- [x] myrepos module, suspend-then-hibernate on laptops, swaylock + screen sleep, shared ssh config
- [x] 1Password SSH agent for git, one setting for the agent socket
- [x] disko layouts for workstations and servers
- [x] battery warnings + hibernate on laptops, notifications
- [x] nix-lap-hp-alpha installed with disko + nixos-anywhere (2026-12-31)
- [x] WireGuard to the management VLAN on nix-lap-x230-alpha, at home and away
