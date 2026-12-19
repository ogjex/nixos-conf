{ config, ... }:
{
  flake.modules.nixos.desktop =
    { lib, ... }:
    {
      imports = with config.flake.modules.nixos; [
        workstation
        hibernation # available, off unless the host enables it
        optical-ripping
      ];

      networking.networkmanager.enable = lib.mkDefault true;
      powerManagement.cpuFreqGovernor = lib.mkDefault "performance";

      my.idle.screenOffMinutes = lib.mkDefault 15;
    };
}
