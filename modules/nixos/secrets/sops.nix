# sops-nix wiring, part of the "base" aspect so every host has it.
#
# Secret files (all encrypted, see /.sops.yaml for who can read which):
#   secrets/common.yaml          every host      (user password, git identity, ssh authorized keys)
#   secrets/workstations.yaml    laptops+desktops (wifi, ssh client key, LAN host map)
#   secrets/servers.yaml         servers          (tailscale auth key)
#   secrets/hosts/<host>.yaml    that host only   (syncthing cert/key, static IP, ...)
#
# Each host decrypts with its own post-quantum age key, /var/lib/sops-nix/key.txt.
# It's not derived from the SSH host key: those can't be post-quantum.
{ inputs, ... }:
{
  flake.modules.nixos.base =
    { config, lib, pkgs, ... }:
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
          # Post-quantum key, made on the machine itself the first time it's needed
          # (age >= 1.4 makes post-quantum keys by default).
          keyFile = "/var/lib/sops-nix/key.txt";
          generateKey = true;
          # The old way. Becomes [ ] once `scripts/sops-pq.sh add` has run,
          # and before `finish` (don't delete the line: sops-nix defaults to the host key).
          sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
        };
        gnupg.sshKeyPaths = [ ];
      };

      # Public half, readable by everyone, so .sops.yaml can be filled in over SSH
      config.system.activationScripts.sops-age-pub = lib.stringAfter [ "generate-age-key" ] ''
        ${pkgs.age}/bin/age-keygen -y /var/lib/sops-nix/key.txt > /var/lib/sops-nix/key.pub
        chmod 755 /var/lib/sops-nix; chmod 644 /var/lib/sops-nix/key.pub
      '';
    };
}
