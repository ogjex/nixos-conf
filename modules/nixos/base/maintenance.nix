{
  flake.modules.nixos.base =
    { lib, ... }:
    {
      # /boot is 1 GB; without a limit old kernels eventually fill it and rebuilds fail
      boot.loader.systemd-boot.configurationLimit = lib.mkDefault 10;

      boot.tmp.cleanOnBoot = true;                     # empty /tmp at boot

      services.journald.extraConfig = ''
        SystemMaxUse=500M
      '';

      services.smartd.enable = lib.mkDefault true;     # disk health warnings in the journal
    };
}
