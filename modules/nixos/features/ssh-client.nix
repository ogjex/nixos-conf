# Client-side SSH for workstations:
#  * the user's private key is decrypted to /run/secrets (never into $HOME or the store)
#  * a LAN "address book" (hostnames -> IPs, remote usernames) is rendered from sops
#    and included into /etc/ssh/ssh_config, so `ssh nix-srv` just works.
#
# secrets/workstations.yaml:
#   ssh:
#     id_ed25519: |
#       -----BEGIN OPENSSH PRIVATE KEY-----
#       ...
#   lan:
#     nix-srv_ip: 192.168.x.y
#     nix-srv_user: ...
#     nix-desk_ip: ...
#     nix-lap_ip: ...
{ config, ... }:
let
  user = config.flake.meta.owner.username;
in
{
  flake.modules.nixos.ssh-client =
    { config, lib, ... }:
    let
      ws = config.my.secrets.workstations;
      ph = config.sops.placeholder;
    in
    {
      sops.secrets = {
        "ssh/id_ed25519" = {
          sopsFile = ws;
          owner = user;
          mode = "0400";
        };
        "lan/nix-srv_ip".sopsFile = ws;
        "lan/nix-srv_user".sopsFile = ws;
        "lan/nix-desk_ip".sopsFile = ws;
        "lan/nix-lap_ip".sopsFile = ws;
      };

      sops.templates."ssh_config-lan" = {
        mode = "0444";
        content = ''
          Host nix-srv
            HostName ${ph."lan/nix-srv_ip"}
            User ${ph."lan/nix-srv_user"}
          Host nix-desk
            HostName ${ph."lan/nix-desk_ip"}
          Host nix-lap
            HostName ${ph."lan/nix-lap_ip"}
        '';
      };

      programs.ssh.extraConfig = ''
        Include ${config.sops.templates."ssh_config-lan".path}

        Match localuser ${user}
          IdentityFile ${config.sops.secrets."ssh/id_ed25519".path}
          IdentityFile ~/.ssh/id_ed25519
      '';
    };
}
