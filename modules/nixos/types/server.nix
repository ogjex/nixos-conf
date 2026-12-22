# Headless, key-only SSH, static IP from sops, joins tailscale.
{ config, ... }:
{
  flake.modules.nixos.server =
    { lib, ... }:
    {
      imports = with config.flake.modules.nixos; [
        base
        containers
        static-network
        tailscale
      ];

      services.openssh.settings.PasswordAuthentication = false;
      networking.firewall = {
        enable = true;
        allowedTCPPorts = [ 22 ];
      };
      services.fail2ban.enable = true;
      my.tailscale.authKeyFromSops = true;
      # Servers reboot themselves into new kernels at night.
      system.autoUpgrade = {
        allowReboot = true;
        rebootWindow = {
          lower = "03:00";
          upper = "05:00";
        };
      };
      nix.gc.dates = "weekly";

      fonts.fontconfig.enable = lib.mkDefault false;
      boot.loader.timeout = 1;
    };
}
