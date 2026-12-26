# WireGuard tunnel to the management VLAN (OPNsense is the other end).
#   mgmt-home: calls OPNsense's LAN address, no Tailscale involved
#   mgmt-away: calls OPNsense's Tailscale address
# Same keys and tunnel IP, so only one runs at a time.
# Values come from the host's own secrets file, under wireguard:
{
  flake.modules.nixos.wireguard-mgmt =
    { config, lib, ... }:
    let
      ph = name: config.sops.placeholder."wireguard/${name}";

      tunnel = endpoint: extra: ''
        [Interface]
        PrivateKey = ${ph "privateKey"}
        Address = ${ph "address"}
        ${extra}
        [Peer]
        PublicKey = ${ph "serverPublicKey"}
        PresharedKey = ${ph "presharedKey"}
        Endpoint = ${ph endpoint}
        AllowedIPs = ${ph "allowedIPs"}
      '';
    in
    {
      sops.secrets = lib.genAttrs (map (n: "wireguard/${n}") [
        "privateKey"
        "presharedKey"
        "serverPublicKey"
        "address"
        "allowedIPs"
        "endpointHome"
        "endpointAway"
      ]) (_: { });

      sops.templates."mgmt-home.conf".content = tunnel "endpointHome" "";
      sops.templates."mgmt-away.conf".content = tunnel "endpointAway" "MTU = 1200\n";

      networking.wg-quick.interfaces = lib.genAttrs [ "mgmt-home" "mgmt-away" ] (n: {
        configFile = config.sops.templates."${n}.conf".path;
        autostart = false;
      });

      # starting one stops the other
      systemd.services.wg-quick-mgmt-home = {
        conflicts = [ "wg-quick-mgmt-away.service" ];
        after = [ "wg-quick-mgmt-away.service" ];
      };
    };
}
