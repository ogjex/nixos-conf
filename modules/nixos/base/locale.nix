{ config, ... }:
let
  inherit (config.flake.meta) timeZone;
in
{
  flake.modules.nixos.base = {
    time.timeZone = timeZone;

    i18n.defaultLocale = "en_DK.UTF-8";
    i18n.extraLocaleSettings =
      builtins.listToAttrs (
        map (k: { name = k; value = "da_DK.UTF-8"; }) [
          "LC_ADDRESS" "LC_IDENTIFICATION" "LC_MEASUREMENT" "LC_MONETARY"
          "LC_NAME" "LC_NUMERIC" "LC_PAPER" "LC_TELEPHONE" "LC_TIME"
        ]
      );

    services.xserver.xkb = {
      layout = "dk";
      variant = "winkeys";
    };
    console.keyMap = "dk-latin1";
  };
}
