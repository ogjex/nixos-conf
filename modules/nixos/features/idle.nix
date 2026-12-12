# Idle handling for the mango session (no Home Manager needed):
#   * screen off after N minutes (wlopm, via wlr-output-power-management)
#   * optional lock when the screen goes off
#   * always lock before suspend/hibernate (swayidle -w + before-sleep)
# Types set the numbers: laptops 10 min + lock, desktops 15 min.
{
  flake.modules.nixos.idle =
    { config, lib, pkgs, ... }:
    let
      cfg = config.my.idle;
      lock = "${pkgs.swaylock}/bin/swaylock -f -c 000000";
      wlopm = "${pkgs.wlopm}/bin/wlopm";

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

      # screens off now, back on at the first key/mouse input;
      # laptops (lockOnScreenOff) lock first, desktops don't
      screen-off = pkgs.writeShellScriptBin "screen-off" ''
        exec ${pkgs.swayidle}/bin/swayidle -w \
          timeout 1 '${lib.optionalString cfg.lockOnScreenOff "${lock} && "}${wlopm} --off "*"' \
          resume '${wlopm} --on "*"; kill $PPID'
      '';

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
        environment.systemPackages = [ screen-off mango-idle pkgs.wlopm pkgs.swaylock ];
        security.pam.services.swaylock = { };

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
          serviceConfig = {
            ExecStart = lib.getExe mango-idle;
            Restart = "on-failure";
          };
        };
      };
    };
}
