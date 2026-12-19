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
         # makemkv: disabled for now. nixpkgs' 2.0.0 source hash no longer matches
        # the tarball makemkv.com currently serves. Re-enable
        # once nixpkgs is updated; until then rip inside the distrobox.
        # makemkv
        mkvtoolnix
        mediainfo
      ];
    };
}
