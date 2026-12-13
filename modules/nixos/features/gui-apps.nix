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

      environment.systemPackages = with pkgs; [
        signal-desktop
        vivaldi
        librewolf
        chromium
        libreoffice
        pdftk
        pandoc
        plantuml
        drawio
        texliveFull
        leaf-markdown-viewer
        vifm
        vimv
        highlight
        dislocker
        ntfs3g
        swayimg
        fuzzel
        dunst
        libnotify
      ];
      xdg.mime.defaultApplications = {
        "image/png" = "swayimg.desktop";
        "image/jpeg" = "swayimg.desktop";
        "image/webp" = "swayimg.desktop";
        "image/gif" = "swayimg.desktop";
      };
    };
}
