{ config, ... }:
let
  user = config.flake.meta.owner.username;
in
{
  flake.modules.nixos.gui-apps =
    { pkgs, ... }:
    {
      programs._1password.enable = true;
      programs._1password-gui = {
        enable = true;
        polkitPolicyOwners = [ user ];
      };
      programs.wireshark = {
        enable = true;
        package = pkgs.wireshark;   # GUI; the default is the CLI-only tshark
      };
      users.users.${user}.extraGroups = [ "wireshark" ];

      environment.systemPackages = with pkgs; [
        signal-desktop
        vivaldi
        librewolf
        chromium
        libreoffice
        vlc
        pdftk
        pandoc
        plantuml
        drawio
        texliveFull
        leaf-markdown-viewer
        vifm
        highlight
        dislocker
        ntfs3g
        gparted
        parted
        fdisk
        gdisk
        swayimg
      ];
      xdg.mime.defaultApplications = {
        "image/png" = "swayimg.desktop";
        "image/jpeg" = "swayimg.desktop";
        "image/webp" = "swayimg.desktop";
        "image/gif" = "swayimg.desktop";
      };
    };
}
