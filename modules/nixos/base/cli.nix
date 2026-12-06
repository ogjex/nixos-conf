# CLI toolbox + shell that every machine gets (servers included).
{
  flake.modules.nixos.base =
    { pkgs, ... }:
    {
      environment.systemPackages = with pkgs; [
        vim
        wget
        curl
        git
        nmap
        net-tools
        netcat
        iperf3
        sops
        age
        ssh-to-age
        tmux
        fzf
        bat
        eza
        fd
        ripgrep
        btop
        htop
        tealdeer
        fastfetch
        starship
        zsh
        yq
      ];

      programs.zoxide.enable = true;

      programs.bash = {
        completion.enable = true;
        interactiveShellInit = ''
          set -o vi
        '';
        shellAliases = {
          ls = "eza --icons --git --group-directories-first";
          ll = "eza -lah --icons --git --group-directories-first";
          tree = "eza --tree --icons";
        };
      };
    };
}
