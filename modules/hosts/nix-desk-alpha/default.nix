# nix-desk-alpha — desktop (the machine the original config was written for).
{ config, ... }:
{
  configurations.nixos.nix-desk-alpha.module = {
    imports = with config.flake.modules.nixos; [
      luks-lvm
      desktop
      host-nix-desk-hardware
    ];

    my.ripping.nfsExport = "truenas.lab.mrph.dk:/mnt/storage-pve-nas/media/video";   # SERVER:PATH from step 1
    base.hibernation = {
      enable = true;
      device = "/dev/disk/by-label/NIXOS_SWAP";
      hibernateAfterSleepDelay = "12h";
    };

    system.stateVersion = "26.05";
  };
}
