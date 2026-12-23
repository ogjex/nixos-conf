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
        unzip
        lsusb
        vimv
        yq
        jq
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
