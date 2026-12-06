# nix-lap — laptop. Rename freely; the attribute name becomes the hostname.
{ config, ... }:
{
  configurations.nixos.nix-lap-x230-alpha.module = {
    imports = with config.flake.modules.nixos; [
      laptop
      host-nix-lap-hardware
    ];

    base.hibernation.device = "/dev/disk/by-label/NIXOS_SWAP";

    system.stateVersion = "26.05";
  };
}
