# Idle handling, locking and backgrounds for the mango session (no Home Manager):
#   * ~/.config/backgrounds/{desktop,lock}: drop images there (jpg/png/webp)
#   * wallpaper    : random image from desktop/ via swaybg   (mango: exec_once=wallpaper)
#   * lock-screen  : swaylock with a random image from lock/, black if empty
#   * screen-off   : screens off now, wake on input; laptops lock first
#   * mango-idle   : screens off after N minutes (+ lock on laptops), lock before sleep
# Types set the numbers: laptops 10 min + lock, desktops 15 min, no lock.
{ config, ... }:
let
  user = config.flake.meta.owner.username;
  bg = "/home/${user}/.config/backgrounds";
in
{
  flake.modules.nixos.idle =
    { config, lib, pkgs, ... }:
    let
      cfg = config.my.idle;
      wlopm = "${pkgs.wlopm}/bin/wlopm";

      # print one random image from a folder (nothing if empty)
      pick = dir: ''
        ${pkgs.findutils}/bin/find "${dir}" -type f -not -path '*/.stversions/*' \
          \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) \
          | ${pkgs.coreutils}/bin/shuf -n1
      '';

      wallpaper = pkgs.writeShellScriptBin "wallpaper" ''
        img=$(${pick "${bg}/desktop"})
        [ -n "$img" ] || exit 0
        ${pkgs.procps}/bin/pkill -x swaybg || true
        exec ${pkgs.swaybg}/bin/swaybg -m fill -i "$img"
      '';

      lock-screen = pkgs.writeShellScriptBin "lock-screen" ''
        img=$(${pick "${bg}/lock"})
        if [ -n "$img" ]; then
          exec ${pkgs.swaylock}/bin/swaylock -f -s fill -i "$img"
        else
          exec ${pkgs.swaylock}/bin/swaylock -f -c 000000
        fi
      '';
      lock = "${lock-screen}/bin/lock-screen";

      screen-off = pkgs.writeShellScriptBin "screen-off" ''
        exec ${pkgs.swayidle}/bin/swayidle -w \
          timeout 1 '${lib.optionalString cfg.lockOnScreenOff "${lock} && "}${wlopm} --off "*"' \
          resume '${wlopm} --on "*"; kill $PPID'
      '';

      off = toString (cfg.screenOffMinutes * 60);
      args =
        [ "-w" ]
        ++ lib.optionals cfg.lockOnScreenOff [ "timeout" off lock ]
        ++ [
          "timeout" off ''${wlopm} --off "*"''
          "resume" ''${wlopm} --on "*"''
          "before-sleep" lock
          "after-resume" ''${wlopm} --on "*"''
        ];

      mango-idle = pkgs.writeShellScriptBin "mango-idle" ''
        exec ${pkgs.swayidle}/bin/swayidle ${lib.escapeShellArgs args}
      '';
    in
    {
      options.my.idle = {
        screenOffMinutes = lib.mkOption {
          type = lib.types.ints.positive;
          default = 15;
        };
        lockOnScreenOff = lib.mkOption {
          type = lib.types.bool;
          default = false;
        };
      };

      config = {
        environment.systemPackages = [
          mango-idle
          screen-off
          lock-screen
          wallpaper
          pkgs.wlopm
          pkgs.swaylock
          pkgs.swaybg
        ];
        security.pam.services.swaylock = { };

        systemd.tmpfiles.rules = [
          "d /home/${user}/.config        0755 ${user} users -"
          "d ${bg}                        0755 ${user} users -"
          "d ${bg}/desktop                0755 ${user} users -"
          "d ${bg}/lock                   0755 ${user} users -"
        ];

        # mango runs `systemctl --user start mango-session.target` at startup, but only
        # its Home Manager module defines that target. Define it here so
        # graphical-session.target (and services hanging off it) come up.
        systemd.user.targets.mango-session = {
          description = "mango compositor session";
          bindsTo = [ "graphical-session.target" ];
          wants = [ "graphical-session-pre.target" ];
          after = [ "graphical-session-pre.target" ];
        };

        systemd.user.services.mango-idle = {
          description = "Idle management (screen off, lock)";
          wantedBy = [ "graphical-session.target" ];
          partOf = [ "graphical-session.target" ];
          after = [ "graphical-session.target" ];
          unitConfig.StartLimitIntervalSec = 0; # never give up, this is what locks the screen
          serviceConfig = {
            ExecStart = lib.getExe mango-idle;
            Restart = "always";                 # it exits cleanly when mango quits
            RestartSec = 3;
          };
        };
      };
    };
}
