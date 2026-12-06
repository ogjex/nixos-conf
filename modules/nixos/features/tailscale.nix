# Tailscale, auto-joined with a pre-auth key from sops (servers.yaml).
{
  flake.modules.nixos.tailscale =
    { config, ... }:
    {
      sops.secrets."tailscale/authKey".sopsFile = config.my.secrets.servers;
      services.tailscale = {
        enable = true;
        authKeyFile = config.sops.secrets."tailscale/authKey".path;
        openFirewall = true;
      };
    };
}
