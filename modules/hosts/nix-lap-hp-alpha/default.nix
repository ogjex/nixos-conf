# nix-lap-hp-alpha — HP laptop (hardware.nix is still a placeholder).
{ config, ... }:
{
  configurations.nixos.nix-lap-hp-alpha.module = {
    imports = with config.flake.modules.nixos; [
      laptop
      host-nix-lap-hp-alpha-hardware
    ];

    base.hibernation.device = "/dev/disk/by-label/NIXOS_SWAP";

    system.stateVersion = "26.05";
  };
}
