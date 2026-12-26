{
  flake.modules.nixos.wireguard-mgmt =
    { config, lib, ... }:
    let
      names = [ "mgmt-home" "mgmt-away" ];
    in
    {
      sops.secrets = lib.genAttrs (map (n: "wireguard/${n}") names) (_: { });

      networking.wg-quick.interfaces = lib.genAttrs names (n: {
        configFile = config.sops.secrets."wireguard/${n}".path;
        autostart = false;
      });

      # starting one stops the other
      systemd.services.wg-quick-mgmt-home = {
        conflicts = [ "wg-quick-mgmt-away.service" ];
        after = [ "wg-quick-mgmt-away.service" ];
      };
    };
}
