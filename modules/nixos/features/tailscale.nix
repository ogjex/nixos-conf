# Tailscale on every machine that imports it.
#  * workstations: join once by hand (`sudo tailscale up --accept-routes`), stays logged in
#  * servers (my.tailscale.authKeyFromSops): join automatically with the pre-auth key
#    from secrets/servers.yaml (tailscale/authKey)
{
  flake.modules.nixos.tailscale =
    { config, lib, ... }:
    {
      options.my.tailscale.authKeyFromSops =
        lib.mkEnableOption "joining automatically with tailscale/authKey from servers.yaml";

      config = lib.mkMerge [
        {
          services.tailscale = {
            enable = true;
            openFirewall = true;
            useRoutingFeatures = lib.mkDefault "client"; # accept subnet routes / exit nodes
          };
        }
        (lib.mkIf config.my.tailscale.authKeyFromSops {
          sops.secrets."tailscale/authKey".sopsFile = config.my.secrets.servers;
          services.tailscale.authKeyFile = config.sops.secrets."tailscale/authKey".path;
        })
      ];
    };
}
