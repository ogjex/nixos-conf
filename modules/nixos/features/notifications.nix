# Desktop notifications (Wayland): dunst, started on demand via D-Bus
# the first time anything sends a notification (notify-send, apps, battery-warn).
{
  flake.modules.nixos.notifications =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [ dunst libnotify fuzzel ];
      services.dbus.packages = [ pkgs.dunst ];   # org.freedesktop.Notifications -> dunst
      systemd.packages = [ pkgs.dunst ];         # dunst.service (user) for that activation
    };
}
