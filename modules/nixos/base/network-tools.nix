# Network diagnostics on every machine (servers included).
{
  flake.modules.nixos.base =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [
        nmap
        net-tools
        netcat
        iperf3
        openssl          # certs: openssl s_client / x509
        dnsutils         # dig, nslookup
        mtr              # traceroute + ping in one
        traceroute
        tcpdump
        socat
        whois
        ethtool
        wireguard-tools  # wg
      ];

      programs.mtr.enable = true;   # lets mtr run without sudo
    };
}
