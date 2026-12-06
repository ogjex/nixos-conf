# systemd-networkd static addressing where the address, gateway and DNS live
# in sops. The .network unit is rendered by sops-nix straight into
# /etc/systemd/network, so the IP plan is not in the repo or the Nix store.
#
# secrets/hosts/<host>.yaml:
#   net:
#     address: 192.168.1.10/24
#     gateway: 192.168.1.1
#     dns: 192.168.1.1
{
  flake.modules.nixos.static-network =
    { config, lib, ... }:
    let
      cfg = config.my.staticNetwork;
      ph = config.sops.placeholder;
    in
    {
      options.my.staticNetwork.interface = lib.mkOption {
        type = lib.types.str;
        example = "enp3s0";
        description = "Interface (or glob, e.g. \"en*\") to configure.";
      };

      config = {
        networking.useNetworkd = true;
        networking.useDHCP = false;
        networking.networkmanager.enable = false;
        systemd.network.enable = true;

        sops.secrets."net/address" = { };
        sops.secrets."net/gateway" = { };
        sops.secrets."net/dns" = { };

        sops.templates."10-static.network" = {
          path = "/etc/systemd/network/10-static.network";
          group = "systemd-network";
          mode = "0440";
          restartUnits = [ "systemd-networkd.service" ];
          content = ''
            [Match]
            Name=${cfg.interface}

            [Network]
            Address=${ph."net/address"}
            Gateway=${ph."net/gateway"}
            DNS=${ph."net/dns"}
          '';
        };
      };
    };
}
