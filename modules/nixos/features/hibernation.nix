# Opt-in hibernation (moved from modules/hibernation.nix; option names unchanged).
{
  flake.modules.nixos.hibernation =
    { config, lib, ... }:
    let
      cfg = config.base.hibernation;
    in
    {
      options.base.hibernation = {
        enable = lib.mkEnableOption "hibernation";
        device = lib.mkOption {
          type = lib.types.str;
          description = "Swap device holding the hibernation image (see lsblk).";
          example = "/dev/disk/by-label/NIXOS_SWAP";
        };
        hibernateAfterSleepDelay = lib.mkOption {
          type = lib.types.str;
          default = "2h";
          description = "Hibernate after sleeping for this long.";
        };
      };

      config = lib.mkIf cfg.enable {
        powerManagement.enable = true;
        boot.kernelParams = [ "resume=${cfg.device}" ];
        security.protectKernelImage = false;

        environment.etc."polkit-1/localauthority/50-local.d/com.ubuntu.enable-hibernate.pkla".text = ''
          [Re-enable hibernate by default in upower]
          Identity=unix-user:*
          Action=org.freedesktop.upower.hibernate
          ResultActive=yes

          [Re-enable hibernate by default in logind]
          Identity=unix-user:*
          Action=org.freedesktop.login1.hibernate;org.freedesktop.login1.handle-hibernate-key;org.freedesktop.login1;org.freedesktop.login1.hibernate-multiple-sessions;org.freedesktop.login1.hibernate-ignore-inhibit
          ResultActive=yes
        '';

        services.logind.settings.Login = {
          HandleLidSwitch = "suspend-then-hibernate";
          HandlePowerKey = "suspend-then-hibernate";
          IdleAction = "suspend-then-hibernate";
          IdleActionSec = "2m";
        };

        systemd.sleep.settings.Sleep.HibernateDelaySec = cfg.hibernateAfterSleepDelay;
      };
    };
}
