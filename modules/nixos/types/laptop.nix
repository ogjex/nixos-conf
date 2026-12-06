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
      ];

      # Laptops hibernate by default; host only needs to set base.hibernation.device.
      base.hibernation.enable = lib.mkDefault true;
      services.logind.settings.Login.HandleLidSwitchExternalPower = lib.mkDefault "suspend";
    };
}
