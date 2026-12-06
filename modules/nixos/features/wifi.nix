# NetworkManager with Wi-Fi profiles whose SSIDs and PSKs come from sops.
# NetworkManager substitutes $VARS in ensureProfiles from the environment file,
# so neither the SSID nor the passphrase ever reaches the Nix store.
#
# secrets/workstations.yaml:
#   wifi:
#     home_ssid: ...
#     home_psk: ...
#     work_ssid: ...
#     work_psk: ...
{
  flake.modules.nixos.wifi =
    { config, lib, ... }:
    let
      networks = [ "home" "work" ]; # add more names here + matching keys in sops
      sec = n: k: config.sops.placeholder."wifi/${n}_${k}";
      upper = lib.toUpper;
    in
    {
      networking.networkmanager.enable = true;
      # Note: the old config also set networking.wireless.enable = true; NetworkManager
      # drives wpa_supplicant itself, so that line is gone.

      sops.secrets = lib.listToAttrs (
        lib.concatMap (n: [
          { name = "wifi/${n}_ssid"; value.sopsFile = config.my.secrets.workstations; }
          { name = "wifi/${n}_psk"; value.sopsFile = config.my.secrets.workstations; }
        ]) networks
      );

      sops.templates."networkmanager-wifi.env" = {
        restartUnits = [ "NetworkManager-ensure-profiles.service" ];
        content = lib.concatMapStrings (n: ''
          ${upper n}_SSID=${sec n "ssid"}
          ${upper n}_PSK=${sec n "psk"}
        '') networks;
      };

      networking.networkmanager.ensureProfiles = {
        environmentFiles = [ config.sops.templates."networkmanager-wifi.env".path ];
        profiles = lib.genAttrs networks (n: {
          connection = {
            id = n;
            type = "wifi";
          };
          wifi = {
            mode = "infrastructure";
            ssid = "$" + "${upper n}_SSID";
          };
          wifi-security = {
            key-mgmt = "wpa-psk";
            psk = "$" + "${upper n}_PSK";
          };
          ipv4.method = "auto";
          ipv6.method = "auto";
        });
      };
    };
}
