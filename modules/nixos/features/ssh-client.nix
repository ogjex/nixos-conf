# Client-side SSH for workstations:
#  * per-host user key from secrets/hosts/<host>.yaml (ssh/id_ed25519 + ssh/id_ed25519_pub),
#    linked into ~/.ssh for tools that only look there
#  * LAN address book (host -> IP) from secrets/workstations.yaml, included in ssh_config
{ config, ... }:
let
  user = config.flake.meta.owner.username;
  lanHosts = [ "nix-desk-alpha" "nix-lap-x230-alpha" "nix-lap-hp-alpha" ];
in
{
  flake.modules.nixos.ssh-client =
    { config, lib, ... }:
    let
      ws = config.my.secrets.workstations;
      ph = config.sops.placeholder;
      sec = config.sops.secrets;
    in
    {
      sops.secrets = {
        # from the host's own file (defaultSopsFile)
        "ssh/id_ed25519" = {
          owner = user;
          mode = "0400";
        };
        "ssh/id_ed25519_pub" = {
          owner = user;
          mode = "0444";
        };
      }
      // lib.genAttrs (map (h: "lan/${h}_ip") lanHosts) (_: { sopsFile = ws; });

      sops.templates."ssh_config-lan" = {
        mode = "0444";
        content = lib.concatMapStrings (h: ''
          Host ${h}
            HostName ${ph."lan/${h}_ip"}
        '') lanHosts;
      };

      programs.ssh.extraConfig = ''
        Include ${config.sops.templates."ssh_config-lan".path}

        Match localuser ${user}
          IdentityFile ${sec."ssh/id_ed25519".path}
      '';

      systemd.tmpfiles.rules = [
        "d  /home/${user}/.ssh                0700 ${user} users -"
        "L+ /home/${user}/.ssh/id_ed25519     -    -       -     - ${sec."ssh/id_ed25519".path}"
        "L+ /home/${user}/.ssh/id_ed25519.pub -    -       -     - ${sec."ssh/id_ed25519_pub".path}"
      ];
    };
}
