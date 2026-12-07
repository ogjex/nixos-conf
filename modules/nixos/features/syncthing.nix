# Syncthing with a stable, per-host identity from sops (cert.pem/key.pem),
# so reinstalling a machine keeps its device ID.
#
# secrets/hosts/<host>.yaml:
#   syncthing:
#     cert: |  (contents of cert.pem)
#     key:  |  (contents of key.pem)
{ config, ... }:
let
  user = config.flake.meta.owner.username;
in
{
  flake.modules.nixos.syncthing =
    { config, ... }:
    {
      sops.secrets."syncthing/cert".owner = user; # from the host file (defaultSopsFile)
      sops.secrets."syncthing/key".owner = user;

      systemd.services.syncthing.environment.STNODEFAULTFOLDER = "true";
      systemd.tmpfiles.rules = [
        "d /home/${user}/.config 0755 ${user} users -"
      ];
      services.syncthing = {
        enable = true;
        inherit user;
        group = "users";
        configDir = "/home/${user}/.config/syncthing";
        cert = config.sops.secrets."syncthing/cert".path;
        key = config.sops.secrets."syncthing/key".path;
        # Device IDs are derived from the *public* cert and are needed at eval time,
        # so they can go straight into settings.devices when you are ready:
        # overrideDevices = true;
        # settings.devices."nix-srv".id = "XXXXXXX-...";
      };
    };
}
