# nix-lap-x230-alpha — ThinkPad X230 laptop.
{ config, ... }:
{
  configurations.nixos.nix-lap-x230-alpha.module = {
    imports = with config.flake.modules.nixos; [
      luks-lvm
      laptop
      host-nix-lap-x230-alpha-hardware
      wireguard-mgmt
    ];

    base.hibernation.device = "/dev/disk/by-label/NIXOS_SWAP";

    system.stateVersion = "26.05";
  };
}
