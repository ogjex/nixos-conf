# sops-nix wiring, part of the "base" aspect so every host has it.
#
# Secret files (all encrypted, see /.sops.yaml for who can read which):
#   secrets/common.yaml          every host      (user password, git identity, ssh authorized keys)
#   secrets/workstations.yaml    laptops+desktops (wifi, ssh client key, LAN host map)
#   secrets/servers.yaml         servers          (tailscale auth key)
#   secrets/hosts/<host>.yaml    that host only   (syncthing cert/key, static IP, ...)
#
# Each host decrypts with an age key derived from its own SSH host key.
{ inputs, ... }:
{
  flake.modules.nixos.base =
    { config, lib, ... }:
    let
      secretsDir = inputs.self + "/secrets";
    in
    {
      imports = [ inputs.sops-nix.nixosModules.sops ];

      options.my.secrets = lib.mkOption {
        description = "Paths of the sops files this host may use.";
        type = lib.types.attrsOf lib.types.path;
        readOnly = true;
        default = {
          common = secretsDir + "/common.yaml";
          workstations = secretsDir + "/workstations.yaml";
          servers = secretsDir + "/servers.yaml";
          host = secretsDir + "/hosts/${config.networking.hostName}.yaml";
        };
      };

      config.sops = {
        defaultSopsFile = config.my.secrets.host;
        defaultSopsFormat = "yaml";
        age = {
          sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
        };
        gnupg.sshKeyPaths = [ ];
      };
    };
}
