# Laptop battery policy:
#   25 %  -> notification "battery low"
#   15 %  -> critical notification "hibernating at 10 %"
#   10 %  -> UPower hibernates the machine
# Warnings repeat only after the laptop has been on the charger again.
{
  flake.modules.nixos.battery =
    { pkgs, ... }:
    let
      battery-warn = pkgs.writeShellScript "battery-warn" ''
        bat=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -n1)
        [ -n "$bat" ] || exit 0
        cap=$(cat "$bat/capacity")
        status=$(cat "$bat/status")
        state="$XDG_RUNTIME_DIR/battery-warned"

        if [ "$status" != "Discharging" ]; then
          rm -f "$state"
          exit 0
        fi
        warned=$(cat "$state" 2>/dev/null || echo 100)

        if [ "$cap" -le 15 ] && [ "$warned" -gt 15 ]; then
          notify-send -u critical -a battery "Battery $cap%" "Hibernating at 10%. Plug in now."
          echo 15 > "$state"
        elif [ "$cap" -le 25 ] && [ "$warned" -gt 25 ]; then
          notify-send -u normal -a battery "Battery $cap%" "Battery low."
          echo 25 > "$state"
        fi
      '';
    in
    {
      services.upower = {
        enable = true;
        usePercentageForPolicy = true;
        percentageLow = 25;
        percentageCritical = 15;
        percentageAction = 10;
        criticalPowerAction = "Hibernate";
      };

      systemd.user.services.battery-warn = {
        description = "Battery level notifications";
        path = with pkgs; [ libnotify coreutils ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = battery-warn;
        };
      };
      systemd.user.timers.battery-warn = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "1min";
          OnUnitActiveSec = "1min";
        };
      };
    };
}
