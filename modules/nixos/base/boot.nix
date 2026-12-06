{
  flake.modules.nixos.base =
    { lib, ... }:
    {
      boot.loader = {
        timeout = lib.mkDefault 2;
        systemd-boot.enable = lib.mkDefault true;
        efi.canTouchEfiVariables = lib.mkDefault true;
      };
      services.fwupd.enable = lib.mkDefault true;
      services.fstrim.enable = true;
    };
}
