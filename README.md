# nixos-conf

A NixOS fleet in the **dendritic pattern**: every `.nix` file under `modules/` is a
[flake-parts](https://flake.parts) module, loaded automatically by
[import-tree](https://github.com/vic/import-tree). There is no `configuration.nix` and
there is no `specialArgs`. Each file contributes one *aspect* (`flake.modules.nixos.<name>`),
and hosts are simply lists of the aspects they use.

```
flake.nix                      inputs + mkFlake (import-tree ./modules)
.sops.yaml                     which age keys can decrypt which secret file
secrets/
  common.yaml                  (encrypted) every host
  workstations.yaml            (encrypted) laptops + desktops
  servers.yaml                 (encrypted) servers
  hosts/<host>.yaml            (encrypted) one host only
  _examples/                   plaintext templates showing the expected keys
modules/
  flake/        systems, host builder, meta (username/tz/repo), nixvim pkg, devshell
  nixos/base/   aspect "base": nix, locale, boot, users, ssh, git, cli
  nixos/secrets/sops.nix       sops-nix wiring (also part of "base")
  nixos/features/              one aspect per file (wifi, tlp, syncthing, tailscale, ...)
  nixos/types/                 workstation, laptop, desktop, server
  hosts/<host>/                default.nix (what it is) + hardware.nix
```

## Types

| type        | imports                                                                                       |
|-------------|-----------------------------------------------------------------------------------------------|
| workstation | base, desktop-mango, plymouth, audio, fonts, gui-apps, dev-tools, containers, k8s-tools, ssh-client, syncthing, nixvim |
| laptop      | workstation + wifi (sops PSKs) + tlp + hibernation (on by default)                           |
| desktop     | workstation + hibernation (opt-in) + performance governor                                    |
| server      | base + containers + static-network (sops IP) + tailscale (sops key), key-only SSH, fail2ban, nightly reboot window |

Adding a host takes one directory:

```nix
# modules/hosts/nix-lap2/default.nix
{ config, ... }: {
  configurations.nixos.nix-lap2.module = {
    imports = with config.flake.modules.nixos; [ laptop host-nix-lap2-hardware ];
    base.hibernation.device = "/dev/disk/by-label/NIXOS_SWAP";
    system.stateVersion = "26.05";
  };
}
```

Then add the host's age key and a `secrets/hosts/nix-lap2.yaml` rule to `.sops.yaml`.

## What sops covers (and what it can't)

sops-nix decrypts at **activation time** into `/run/secrets`. Anything that only has to
exist as a *file at runtime* can therefore be secret:

| secret                                      | file                 | consumed by                                    |
|---------------------------------------------|----------------------|------------------------------------------------|
| `users/jex/hashedPassword`                  | common               | `users.users.jex.hashedPasswordFile`           |
| `git/name`, `git/email`                     | common               | rendered gitconfig, included by `/etc/gitconfig` |
| `ssh/authorizedKeys`                        | common               | sshd `AuthorizedKeysFile`                      |
| `wifi/<net>_ssid`, `wifi/<net>_psk`         | workstations         | NetworkManager `ensureProfiles` env file       |
| `ssh/id_ed25519`                            | workstations         | `IdentityFile` in `/etc/ssh/ssh_config`        |
| `lan/<host>_ip`, `lan/nix-srv_user`         | workstations         | rendered ssh_config `Host` blocks              |
| `tailscale/authKey`                         | servers              | `services.tailscale.authKeyFile`               |
| `net/address`, `net/gateway`, `net/dns`     | hosts/nix-srv        | rendered `/etc/systemd/network/10-static.network` |
| `syncthing/cert`, `syncthing/key`           | hosts/nix-desk, nix-lap | `services.syncthing.cert/key`               |

Values that NixOS needs **while evaluating** can't come from sops. These are the login
name (`users.users.<name>`), hostnames, and Syncthing device IDs. They live in
`modules/flake/meta.nix` and the host files. The full name and e-mail that used to be
in `configuration.nix` are now in sops. If you want the username out of the public repo
too, move `meta.nix` into a small **private** flake (e.g. `inputs.private.url =
"git+ssh://git@github.com/ogjex/nixos-private"`) and import it from there.

## Bootstrap

```bash
nix develop                                   # sops, age, ssh-to-age, mkpasswd

# 0. ensure folders + files are in place
- modules/hosts/<new machine>
- secrets//<new machine>
# 1. your admin key
mkdir -p ~/.config/sops/age && age-keygen -o ~/.config/sops/age/keys.txt
age-keygen -y ~/.config/sops/age/keys.txt     # -> put into .sops.yaml as admin_jex

# 2. each host's key (the host needs an SSH host key first)
ssh-keyscan -t ed25519 nix-srv | ssh-to-age   # or on the host:
ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub
#    -> put into .sops.yaml as host_<name>

# 3. create encrypted files from the templates (safe to re-run)
mk() { [ -e "$2" ] && { echo "skip $2"; return; }
       mkdir -p "$(dirname "$2")"; cp "$1" "$2" && sops -e -i "$2"; }

mk secrets/_examples/common.yaml       secrets/common.yaml
mk secrets/_examples/workstations.yaml secrets/workstations.yaml
for h in nix-desk-alpha nix-lap-alpha nix-lap-beta; do
  mk secrets/_examples/hosts/workstation-host.yaml secrets/hosts/$h.yaml
done
# servers later: mk secrets/_examples/servers.yaml secrets/servers.yaml
#                mk secrets/_examples/hosts/server-host.yaml secrets/hosts/<srv>.yaml

grep -L '^sops:' secrets/*.yaml secrets/hosts/*.yaml   # must print nothing
sops secrets/common.yaml  # fill out by using 'mkpassword -m yescrypt' ( | wl-copy) and add single quotes '$ksjfsdf...' around it

# 4. after adding/changing keys in .sops.yaml
sops updatekeys secrets/*.yaml secrets/hosts/*.yaml

git add secrets .sops.yaml                    # flakes only see tracked files
sudo nixos-rebuild switch --flake .#nix-desk
```

**Fresh install:** sops needs `/etc/ssh/ssh_host_ed25519_key` *before* first activation.
Generate it in the installer (`ssh-keygen -t ed25519 -N "" -f /mnt/etc/ssh/ssh_host_ed25519_key`),
add its age key to `.sops.yaml`, run `sops updatekeys`, then run `nixos-install`.

**Lock-out warning:** `users.mutableUsers = false`. If `users/jex/hashedPassword` is
missing or the host can't decrypt `common.yaml`, you can't log in with a password. Test
with `nixos-rebuild build` / `test` before you `switch`.


### BACKLOG

- add to .ssh/config (preferably sopsed) the settings that all machines use
- make a myrepos module that git clones all repos and places them in /dev (ensure that all are using ssh cloning so git config is not completely wrong)
- set suspend-then-hibernate as default on laptops
- add swaylock to suspend and after screen sleep
- add screen sleep 
- consider a partly implemented Home Manager for those parts that are nix only
- update this readme
- fix 1password so ssh keys can work correctly
