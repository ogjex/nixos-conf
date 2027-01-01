{
  flake.modules.nixos.tlp =
    { pkgs, ... }:
    {
      services.power-profiles-daemon.enable = false;
      services.tlp = {
        enable = true;
        settings = {
          CPU_SCALING_GOVERNOR_ON_AC = "performance";
          CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
          # requires supported hardware, e.g. ThinkPad
          START_CHARGE_THRESH_BAT0 = 96;
          STOP_CHARGE_THRESH_BAT0 = 100;
        };
      };
      environment.systemPackages = [ pkgs.brightnessctl ];
    };
}
