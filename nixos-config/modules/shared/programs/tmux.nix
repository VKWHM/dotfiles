{
  lib,
  pkgs,
  config,
  ...
}: let
  inherit (lib) mkIf mkOption types;
  formatName = name: builtins.replaceStrings [" "] ["-"] name;
  scriptName = name: ".config/tmux/scripts/${formatName name}.sh";
  scriptNameOnce = name: ".config/tmux/scripts/${formatName name}-once.sh";
  escapeRegex = regex: ''
    $(cat <<END
      ${regex}
    END
    )'';
  searchKey = types.submodule {
    options = {
      name = mkOption {
        type = types.str;
        description = "The name of the search";
      };

      keys = mkOption {
        type = types.submodule {
          options = {
            primary = mkOption {
              type = types.str;
              description = "The primary keybinding to trigger search action";
            };
            once = mkOption {
              type = types.str;
              default = "";
              description = "The keybinding to trigger search action and copy the first result";
            };
          };
        };
        description = "Keybinding configuration";
      };

      search = mkOption {
        type = types.submodule {
          options = {
            regex = mkOption {
              type = types.str;
              description = "The regex to search";
            };
            extraArgs = mkOption {
              type = types.listOf types.str;
              default = [];
              description = "Extra arguments to pass to the search command (ripgrep)";
            };
            pcre = mkOption {
              type = types.bool;
              default = false;
              description = "Whether to use pcre regex";
            };
          };
        };
        description = "Search configuration";
      };

      fzf = mkOption {
        type = types.submodule {
          options = {
            enable = mkOption {
              type = types.bool;
              default = false;
              description = "Whether to use fzf to select from multiple matches";
            };
            preview = mkOption {
              type = types.str;
              default = "";
              description = "A command to generate preview in fzf, {1} is the matched text, {2} is the full line";
            };
          };
        };
        default = {};
        description = "FZF integration settings";
      };

      processing = mkOption {
        type = types.submodule {
          options = {
            preProcessor = mkOption {
              type = types.str;
              default = "";
              description = "A command to preprocess the captured pane content before searching";
            };
            postProcessor = mkOption {
              type = types.str;
              default = "";
              description = "A command to postprocess the matched result before sending to tmux prompt";
            };
          };
        };
        default = {};
        description = "Processing hooks configuration";
      };
    };
  };
in {
  options = {
    programs.tmux.searchKeys = mkOption {
      type = types.listOf searchKey;
      default = [
        {
          name = "Number";
          keys.primary = "C-d";
          search.regex = "[[:digit:]]+";
        }
      ];
      description = ''
        A list of search keys to bind to tmux.
        Each entry should contain a name, keybinding, and regex.
      '';
    };
  };
  config = mkIf (config.home.whmConfig.link.tmux) {
    programs.tmux = {
      enable = true;
      historyLimit = 50000;
      escapeTime = 0;
      keyMode = "vi";
      mouse = true;
      prefix = "C-s";
      terminal = "xterm-256color";
      baseIndex = 1;
      focusEvents = true;
      aggressiveResize = true;
      shell = "${pkgs.zsh}/bin/zsh";
      tmuxinator.enable = true;
      plugins = with pkgs; [
        (mkIf config.programs.fzf.enable (tmuxPlugins.mkTmuxPlugin {
          pluginName = "tmux-fzf";
          rtpFilePath = "main.tmux";
          version = "unstable-2023-10-24";
          src = fetchFromGitHub {
            owner = "sainnhe";
            repo = "tmux-fzf";
            rev = "d62b6865c0e7c956ad1f0396823a6f34cf7452a7";
            hash = "sha256-hVkSQYvBXrkXbKc98V9hwwvFp6z7/mX1K4N3N9j4NN4=";
          };
          postInstall = ''
            find $target -type f -print0 | xargs -0 sed -i -e 's|fzf |${pkgs.fzf}/bin/fzf |g'
            find $target -type f -print0 | xargs -0 sed -i -e 's|sed |${pkgs.gnused}/bin/sed |g'
            find $target -type f -print0 | xargs -0 sed -i -e 's|tput |${pkgs.ncurses}/bin/tput |g'
            find $target -type f -name '.envs' | xargs sed -i -E 's/^TMUX_FZF_BIN.*$/TMUX_FZF_BIN="\$(command -v fzf-tmux)"/'
          '';
          meta = {
            homepage = "https://github.com/sainnhe/tmux-fzf";
            description = "Use fzf to manage your tmux work environment! ";
            longDescription = ''
              Features:
              * Manage sessions (attach, detach*, rename, kill*).
              * Manage windows (switch, link, move, swap, rename, kill*).
              * Manage panes (switch, break, join*, swap, layout, kill*, resize).
              * Multiple selection (support for actions marked by *).
              * Search commands and append to command prompt.
              * Search key bindings and execute.
              * User menu.
              * Popup window support.
            '';
            license = lib.licenses.mit;
            platforms = lib.platforms.unix;
            maintainers = with lib.maintainers; [kyleondy];
          };
        }))
        tmuxPlugins.pain-control
        (lib.mkIf (pkgs.stdenv.hostPlatform.isDarwin == false) tmuxPlugins.sensible)
        # TODO: config tmux yank plugin
        # tmuxPlugins.yank
        # {
        #   plugin = tmuxPlugins.open;
        #   extraConfig = ''
        #     set -g @open 'x'
        #     set -g @open-editor 'f'
        #     set -g @open-S 'https://www.google.com/search?q='
        #   '';
        # }
        {
          plugin = tmuxPlugins.prefix-highlight;
          extraConfig = ''
            set -g @prefix_highlight_fg "#{@thm_bg}"
            set -g @prefix_highlight_bg "#{@thm_pink}"
            set -g @prefix_highlight_empty_attr 'bg=#{@thm_pink},fg=#{@thm_bg}' # default is 'fg=default,bg=default'
            set -g @prefix_highlight_prefix_prompt ' '
            set -g @prefix_highlight_empty_prompt '   '
          '';
        }
        {
          plugin = tmuxPlugins.vim-tmux-navigator;
          extraConfig = ''
            set -g @vim_navigator_mapping_left "C-Left C-h"  # use C-h and C-Left
            set -g @vim_navigator_mapping_right "C-Right C-l"
            set -g @vim_navigator_mapping_up "C-k"
            set -g @vim_navigator_mapping_down "C-j"
            set -g @vim_navigator_mapping_prev ""  # removes the C-\ binding
          '';
        }
        {
          plugin = tmuxPlugins.tmux-floax;
          extraConfig = ''
            set -g @floax-bind '-n M-p'
          '';
        }
      ];
      extraConfig = let
        searchBindings = builtins.concatStringsSep "\n" (builtins.map (binding:
          if binding.search.pcre || binding.fzf.enable
          then
            if binding.keys.once != ""
            then ''
              # ${binding.name} search (prefix + ${binding.keys.primary})
              bind-key ${binding.keys.primary} run-shell "${config.home.homeDirectory}/${scriptName binding.name}"

              # ${binding.name} search (prefix + ${binding.keys.once})
              bind-key ${binding.keys.once} run-shell "${config.home.homeDirectory}/${scriptNameOnce binding.name}"
            ''
            else ''
              # ${binding.name} search (prefix + ${binding.keys.primary})
              bind-key ${binding.keys.primary} run-shell "${config.home.homeDirectory}/${scriptName binding.name}"
            ''
          else ''
            # ${binding.name} search (prefix + ${binding.keys.primary})
            bind-key ${binding.keys.primary} run-shell "\
              if ${pkgs.tmux}/bin/tmux capture-pane -p  | ${pkgs.gnugrep}/bin/grep -qE ${escapeRegex binding.search.regex}; then \
                ${pkgs.tmux}/bin/tmux copy-mode && ${pkgs.tmux}/bin/tmux send-keys -X search-backward ${escapeRegex binding.search.regex}
              else \
                ${pkgs.tmux}/bin/tmux display-message  'No ${lib.strings.toLower binding.name} found!'; \
              fi"
          '')
        config.programs.tmux.searchKeys);
        windowsBindings = builtins.concatStringsSep "\n" (builtins.map (num: ''bind-key -n M-${num} select-window -t ${num}'') ["1" "2" "3" "4" "5" "6" "7" "8" "9"]);
        sessionBindings = ''
          bind-key -n M-` run-shell "${config.home.homeDirectory}/.config/tmux/scripts/next-session.sh"
          bind-key -n M-~ run-shell "${config.home.homeDirectory}/.config/tmux/scripts/prev-session.sh"
        '';
      in
        builtins.concatStringsSep "\n" [windowsBindings sessionBindings searchBindings];
    };
    home.file =
      builtins.listToAttrs (builtins.concatLists (builtins.map (
          binding: let
            matchSystem = builtins.match "^([^-]+)-(linux|darwin)$" pkgs.stdenv.hostPlatform.system;
            clipboardPipe =
              if (builtins.elemAt matchSystem 1) == "linux"
              then ''${pkgs.xsel}/bin/xsel -b >/dev/null''
              else ''pbcopy'';
            preProcessor =
              if binding.processing.preProcessor != ""
              then "${binding.processing.preProcessor} |"
              else "";
            grepFlags =
              if binding.search.pcre
              then "-P"
              else "-E";
            ripgrepFlags =
              [
                "--color=never"
                "--no-filename"
                "--no-line-number"
                "--only-matching"
              ]
              ++ binding.search.extraArgs
              ++ (
                if binding.search.pcre
                then ["--pcre2"]
                else []
              );
            coreutils = "${pkgs.coreutils}/bin";
            withFzf = key: let
              fzfFlags = [
                "--delimiter='\\\\t'"
                "--with-nth=1"
                "--ansi"
                "--multi"
                "--layout=default"
                "--tmux center,40%,65%"
                "--preview-window=top:35%,"
                "--preview='${binding.fzf.preview}'"
              ];
            in ''
              #!${pkgs.bash}/bin/bash
              if ${pkgs.tmux}/bin/tmux capture-pane -p  | ${pkgs.gnugrep}/bin/grep -q ${grepFlags} ${escapeRegex binding.search.regex}; then \
                ${pkgs.tmux}/bin/tmux capture-pane -p  -S - | \
                ${preProcessor} ${pkgs.ripgrep}/bin/rg ${lib.strings.escapeShellArgs (ripgrepFlags ++ ["--json"])} ${escapeRegex binding.search.regex} | \
                ${pkgs.jq}/bin/jq -r 'select(.type=="match") | "\(.data.submatches[0].match.text)\t\(.data.lines.text)"' | ${pkgs.gawk}/bin/awk '!seen[$1]++ && NF > 0' | \
                ${pkgs.fzf}/bin/fzf ${lib.concatStringsSep " " fzfFlags} >/tmp/tspipe3-${formatName binding.name} && ( cat </tmp/tspipe3-${formatName binding.name} | ${coreutils}/cut -f1 | \
                ${coreutils}/tee \
                >(${clipboardPipe}) \
                >(${pkgs.tmux}/bin/tmux load-buffer -) \
                >(${pkgs.tmux}/bin/tmux display-message  "Copied $(cat)") \
                >/dev/null ) || true;
                unlink /tmp/tspipe3-${formatName binding.name}; \
              else \
                ${pkgs.tmux}/bin/tmux display-message  'No ${lib.strings.toLower binding.name} found!'; \
              fi
            '';
            withoutFzf = key: ''
              #!${pkgs.bash}/bin/bash
              if ${pkgs.tmux}/bin/tmux capture-pane -p  | ${pkgs.gnugrep}/bin/grep -q ${grepFlags} ${escapeRegex binding.search.regex}; then \
                ${pkgs.tmux}/bin/tmux capture-pane -p  -S - | \
                ${preProcessor} ${pkgs.ripgrep}/bin/rg ${lib.strings.escapeShellArgs (ripgrepFlags ++ ["--max-count=1"])} ${escapeRegex binding.search.regex} | \
                ${coreutils}/tee \
                >(${clipboardPipe}) \
                >(${pkgs.tmux}/bin/tmux load-buffer -) \
                >(${pkgs.tmux}/bin/tmux display-message  "Copied $(cat)") \
                >/dev/null; \
              else \
                ${pkgs.tmux}/bin/tmux display-message  'No ${lib.strings.toLower binding.name} found!'; \
              fi
            '';
          in
            [
              {
                name = scriptName binding.name;
                value = {
                  enable = true;
                  executable = true;
                  text = (
                    if binding.fzf.enable
                    then withFzf binding.keys.primary
                    else withoutFzf binding.keys.primary
                  );
                };
              }
            ]
            ++ (
              if binding.keys.once != ""
              then [
                {
                  name = scriptNameOnce binding.name;
                  value = {
                    enable = true;
                    executable = true;
                    text = withoutFzf binding.keys.once;
                  };
                }
              ]
              else []
            )
        )
        (builtins.filter (binding: binding.search.pcre || binding.fzf.enable)
          config.programs.tmux.searchKeys)))
      // {
        ".config/tmux/scripts/next-session.sh" = {
          enable = true;
          executable = true;
          text = ''
            #!${pkgs.bash}/bin/bash
            current=$(${pkgs.tmux}/bin/tmux display-message -p '#{session_name}')
            mapfile -t sessions < <(${pkgs.tmux}/bin/tmux list-sessions -F '#{session_name}' | ${pkgs.gnugrep}/bin/grep -v '^scratch$')
            [[ ''${#sessions[@]} -eq 0 ]] && exit 0
            for i in "''${!sessions[@]}"; do
              if [[ "''${sessions[$i]}" == "$current" ]]; then
                next_idx=$(((i + 1) % ''${#sessions[@]}))
                ${pkgs.tmux}/bin/tmux switch-client -t "''${sessions[$next_idx]}"
                exit 0
              fi
            done
            ${pkgs.tmux}/bin/tmux switch-client -t "''${sessions[0]}"
          '';
        };
        ".config/tmux/scripts/prev-session.sh" = {
          enable = true;
          executable = true;
          text = ''
            #!${pkgs.bash}/bin/bash
            current=$(${pkgs.tmux}/bin/tmux display-message -p '#{session_name}')
            mapfile -t sessions < <(${pkgs.tmux}/bin/tmux list-sessions -F '#{session_name}' | ${pkgs.gnugrep}/bin/grep -v '^scratch$')
            [[ ''${#sessions[@]} -eq 0 ]] && exit 0
            for i in "''${!sessions[@]}"; do
              if [[ "''${sessions[$i]}" == "$current" ]]; then
                prev_idx=$(((i - 1 + ''${#sessions[@]}) % ''${#sessions[@]}))
                ${pkgs.tmux}/bin/tmux switch-client -t "''${sessions[$prev_idx]}"
                exit 0
              fi
            done
            ${pkgs.tmux}/bin/tmux switch-client -t "''${sessions[0]}"
          '';
        };
      };
    utils.theme.autoconfig.no-init = {
      light = ''
        if _tmux_env=$(tmux show-environment 2>/dev/null); then
          if ! echo $_tmux_env | grep -q "WHM_APPEARANCE=Light"; then
            tmux set-environment WHM_APPEARANCE Light
            tmux source-file ~/.tmux.conf ~/.config/tmux/tmux.conf
          fi
        fi
      '';
      dark = ''
        if _tmux_env=$(tmux show-environment 2>/dev/null); then
          if ! echo $_tmux_env | grep -q "WHM_APPEARANCE=Dark"; then
            tmux set-environment WHM_APPEARANCE Dark
            tmux source-file ~/.tmux.conf ~/.config/tmux/tmux.conf
          fi
        fi
      '';
    };
  };
}
