{
  flake.modules.nixos.dark-mode =
    { pkgs, ... }:
    {
      programs.dconf.profiles.user.databases = [{
        settings."org/gnome/desktop/interface" = {
          color-scheme = "prefer-dark";
          gtk-theme = "Adwaita-dark";
        };
      }];

      # mango's wlr portal has no "Settings" interface; the GTK portal provides it,
      # so apps can ask whether the system is dark
      xdg.portal = {
        enable = true;
        extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
        config.common.default = [ "wlr" "gtk" ];
      };
    };
}
