# Wayland session: mango compositor, greetd autologin, sway tooling.
{ inputs, config, ... }:
let
  user = config.flake.meta.owner.username;
in
{
  flake.modules.nixos.desktop-mango =
    { pkgs, config, ... }:
    {
      imports = [ inputs.mangowm.nixosModules.mango ];

      programs.mango.enable = true;
      programs.sway.enable = true;
      security.pam.services.swaylock = { };

      services.greetd = {
        enable = true;
        settings = rec {
          initial_session = {
            command = "${config.programs.mango.package}/bin/mango";
            inherit user;
          };
          default_session = initial_session;
        };
      };

      environment.systemPackages = with pkgs; [
        inputs.mangobar.packages.${pkgs.stdenv.hostPlatform.system}.mangobar
        swayidle
        swayosd
        swaybg
        swaylock
        wlr-randr
        grim
        slurp
        satty
        wlogout
        fuzzel
        wmenu
        xdg-desktop-portal-wlr
        wev
        wl-clipboard
        wl-clip-persist
        cliphist
        wlsunset
        alacritty
        sox
      ];

      programs.bash.shellAliases = {
        copy = "wl-copy";
        paste = "wl-paste";
      };
    };
}
