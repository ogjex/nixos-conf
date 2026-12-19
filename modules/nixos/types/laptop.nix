{ config, ... }:
{
  flake.modules.nixos.laptop =
    { lib, ... }:
    {
      imports = with config.flake.modules.nixos; [
        workstation
        wifi
        tlp
        hibernation
        battery
      ];

      # Laptops hibernate by default; host only needs to set base.hibernation.device.
      base.hibernation = {
        enable = lib.mkDefault true;
        hibernateAfterSleepDelay = lib.mkDefault "1h";
      };
      # lid closed: suspend, hibernate after 1h - on battery and on AC alike
      services.logind.settings.Login.HandleLidSwitchExternalPower = lib.mkDefault "suspend-then-hibernate";

      my.idle = {
        screenOffMinutes = lib.mkDefault 10;
        lockOnScreenOff = lib.mkDefault true;
      };
    };
}
