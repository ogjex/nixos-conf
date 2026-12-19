# Blu-ray / UHD ripping with MakeMKV (desktops).
{ config, ... }:
let
  user = config.flake.meta.owner.username;
in
{
  flake.modules.nixos.optical-ripping =
    { pkgs, ... }:
    {
      # MakeMKV talks to the drive through the SCSI generic device /dev/sgX.
      boot.kernelModules = [ "sg" ];
      users.users.${user}.extraGroups = [ "cdrom" ];

      environment.systemPackages = with pkgs; [
        makemkv # unfree; allowUnfree is set in base/nix.nix
        mkvtoolnix
        mediainfo
      ];
    };
}
