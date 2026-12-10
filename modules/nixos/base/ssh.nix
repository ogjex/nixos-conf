# sshd on every machine. Its ed25519 host key doubles as the sops age identity,
# so it must exist before sops can decrypt anything (see README: bootstrap).
# Authorized keys come from sops so the key list is not published.
{ config, ... }:
let
  user = config.flake.meta.owner.username;
in
{
  flake.modules.nixos.base =
    { config, lib, ... }:
    {
      services.openssh = {
        enable = true;
        hostKeys = [
          {
            path = "/etc/ssh/ssh_host_ed25519_key";
            type = "ed25519";
          }
        ];
        settings = {
          PermitRootLogin = "no";
          PasswordAuthentication = false; # keys only; authorized keys come from sops
          KbdInteractiveAuthentication = lib.mkDefault false;
        };
        # NixOS' own /etc/ssh/authorized_keys.d/%u stays valid, plus the sops one.
        authorizedKeysFiles = [ "/run/secrets/ssh-authorized-keys/%u" ];
      };

      sops.secrets."ssh/authorizedKeys" = {
        sopsFile = config.my.secrets.common;
        path = "/run/secrets/ssh-authorized-keys/${user}";
        owner = user;
        mode = "0444";
      };
    };
}
