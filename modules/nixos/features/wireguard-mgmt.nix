{
  flake.modules.nixos.wireguard-mgmt =
    { config, ... }:
    {
      sops.secrets."wireguard/mgmt" = { };   # from the host's own file

      networking.wg-quick.interfaces.mgmt = {
        configFile = config.sops.secrets."wireguard/mgmt".path;
        autostart = false;
      };
    };
}
