{
  lib,
  pkgs,
  config,
  inputs,
  ...
}: let
  inherit (lib) mkMerge mkOrder concatStrings mkIf;
  cfg = config.programs.zsh;
  rootDir = ../../../../.;
  absPath = path: "${rootDir}/${path}";
  sourceFiles = [
    (absPath "shell/functions.sh")
    (builtins.fetchurl {
      url = "https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/b05d8c3be65091153b4d37cbde9d2ee46f9cba2e/plugins/common-aliases/common-aliases.plugin.zsh";
      sha256 = "c62006db9c1026461c33dfae9c33646f12f034fef1e46e1998d20ea988e232bb";
    })
    (absPath "shell/aliases.sh")
  ];
  aliasColor = "#7287fd";
in {
  config = mkIf cfg.enable {
    programs.zsh = {
      autocd = true;
      dotDir = "${config.xdg.configHome}/zsh.hm";
      initContent = mkMerge [
        # Add ~/.zsh/completion directory path to fpath during compinit initialization
        (mkOrder 521 ''
          fpath+=(${config.home.homeDirectory}/.zsh/completion)
        '')
        # Hack for wrap plugins inside zvm_after_init function :p
        # Wrap plugins
        (mkOrder 899 ''
          read -r -d "" __PLUGINS <<"# History options should be set in .zshrc and after oh-my-zsh sourcing."
        '')
        # Wrap historySubstringSearch
        (mkOrder 1249 ''
          read -r -d "" __PLUGIN_HSS <<EOF
        '')
        (mkOrder 1251 ''
          EOF
        '')
        (mkIf config.programs.fzf.enable (mkOrder 2000 ''
          zstyle ':completion:*:git-checkout:*' sort false
          zstyle ':completion:*:descriptions' format '[%d]'
          zstyle ':completion:*' menu no
          zstyle ':fzf-tab:complete:z:*' fzf-preview 'eza -1 --tree --color=always $realpath'
          zstyle ':fzf-tab:*' use-fzf-default-opts yes
          zstyle ':fzf-tab:*' use-fzf-default-opts yes
          function zvm_after_init() {
            zvm_bindkey viins "^R" fzf-history-widget
            eval $__PLUGIN_HSS
            eval $__PLUGINS
          }
        ''))
        (mkOrder 2001 ''
          if [ -e ~/.nix-profile/etc/profile.d/nix.sh ]; then
            . ~/.nix-profile/etc/profile.d/nix.sh;
          elif [ -e /etc/profile.d/nix.sh ]; then
            . /etc/profile.d/nix.sh;
          fi
          if [[ -f ${pkgs.zsh-vi-mode}/share/zsh-vi-mode/zsh-vi-mode.plugin.zsh ]]; then
            source ${pkgs.zsh-vi-mode}/share/zsh-vi-mode/zsh-vi-mode.plugin.zsh
          fi
        '')
        (
          mkOrder 2002 # Sourcing custom functions and aliases
          
          (
            concatStrings
            (
              builtins.map
              (file: ''
                if [[ -f ${file} ]]; then
                  source ${file}
                fi
              '')
              sourceFiles
            )
          )
        )
        (mkOrder 2100 ''
          # source user configuration
          if [[ -f ~/.zshrc ]]; then
            ${lib.optionalString (config.utils.theme.appearance != "ssh") ''
              if grep -q "Home Manager generated lines" ~/.zshrc; then
                sed -i'.home-manager-backup' "/Home Manager generated lines/,+8d" ~/.zshrc
              fi
            ''}
            source ~/.zshrc
          fi
        '')
        (mkIf config.home.whmConfig.rex.enable (mkOrder 2200 ''
          source "${absPath "terminal/rex/whm/command_history.zsh"}"
        ''))
      ];
      history = {
        size = 100000;
        share = true;
        findNoDups = true;
        extended = true; # timestamp
        ignorePatterns = [
          "whoami"
          "clear"
          "history"
          "ls"
          "ls -l"
          "ls -la"
          "cd"
          "cd ~"
          "cd .."
          "cd ..."
          "cd ...."
          ".."
          "..."
          "...."
        ];
        ignoreSpace = true;
      };
      syntaxHighlighting = {
        enable = true;
        styles = {
          alias = "fg=${aliasColor}";
          unknown-token = "fg=red";
        };
        patterns = let
          dangerous = "fg=black,bold,bg=red";
        in {
          "rm -rf \*" = dangerous;
          "rm -rf /\*" = dangerous;
          "git push origin --force" = dangerous;
        };
      };
      shellGlobalAliases = {
        "..." = "../..";
        "...." = "../../..";
        "....." = "../../../..";
        "......" = "../../../../..";
        "......." = "../../../../..";
        "........" = "../../../../../..";
        "........." = "../../../../../../..";
      };
      historySubstringSearch = {
        enable = true;
        searchUpKey = ["^[[A" "^P"];
        searchDownKey = ["^[[B" "^N"];
      };
      plugins = [
        {
          name = "zsh-alias-finder";
          file = "zsh-alias-finder.plugin.zsh";
          src = inputs.zsh-alias-finder;
        }
        {
          name = "zsh-autopair";
          file = "autopair.zsh";
          src = inputs.zsh-autopair;
        }
      ];
      localVariables = {
        # Alias Finder
        ZSH_ALIAS_FINDER_SUFFIX = "%F{${aliasColor}}";
        ZSH_ALIAS_FINDER_IGNORED = "run-help";
        # vi-mode
        ZVM_LAZY_KEYBINDINGS = "false";
        ZVM_VI_INSERT_ESCAPE_BINDKEY = "jk";
      };
      sessionVariables = let
        nvimConf = "${pkgs.neovim}/bin/nvim -u ${absPath "editor/nvim/whoami-init.lua"}";
      in {
        # forgit
        WHMCONFIG = absPath ".";
        WHMSHELLCONFIG = absPath "shell/.";
        EDITOR = nvimConf;
        ZVM_VI_EDITOR = nvimConf;
      };
    };
  };
}
