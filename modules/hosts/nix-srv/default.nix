# nix-srv — headless server. IP/gateway/DNS come from secrets/hosts/nix-srv.yaml.
{ config, ... }:
{
  configurations.nixos.nix-srv.module = {
    imports = with config.flake.modules.nixos; [
      server
      host-nix-srv-hardware
    ];

    my.staticNetwork.interface = "en*"; # set the real NIC name, e.g. "enp3s0"

    system.stateVersion = "26.05";
  };
}
