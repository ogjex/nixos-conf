# nix-lap-hp-alpha — HP laptop, installed with nixos-anywhere + disko.
{ config, ... }:
{
  configurations.nixos.nix-lap-hp-alpha.module = {
    imports = with config.flake.modules.nixos; [
      laptop
      disk-workstation
      host-nix-lap-hp-alpha-hardware
#      wireguard-mgmt
    ];

    my.disk = {
      device = "/dev/sda"; # check with lsblk in the installer
      # disk < 512 GB? then:
      rootSize = "79G";
      swapSize = "16G";    # = installed RAM
    };

    system.stateVersion = "26.11";
  };
}
