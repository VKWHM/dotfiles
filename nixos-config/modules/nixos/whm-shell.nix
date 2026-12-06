{config, lib, pkgs, ...}: let
  cfg = config.programs.whm-shell;
  root = ../../../.;
  lock = builtins.fromJSON (builtins.readFile (root + /flake.lock));
  pluginNames = [
    "zsh-alias-finder"
    "zsh-autopair"
    "fzf-tab"
    "forgit"
    "yazi-plugin-eza-preview"
    "yazi-plugin-hexyl"
    "yazi-plugin-bypass"
    "yazi-plugin-omp"
  ];
  plugins = lib.genAttrs pluginNames (
    name: builtins.fetchTree lock.nodes.${lock.nodes.root.inputs.${name}}.locked
  );
  nvimConfig = lib.fileset.toSource {
    inherit root;
    fileset = lib.fileset.difference (root + /editor/nvim) (root + /editor/nvim/lazyvim.json);
  };
in {
  options.programs.whm-shell = {
    enable = lib.mkEnableOption "the WHM headless Home Manager profile";
    user = lib.mkOption {
      type = lib.types.str;
      description = "Existing NixOS user whose shell Home Manager manages.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.zsh.enable = true;
    services.openssh.settings.AcceptEnv = ["WHM_APPEARANCE"];

    home-manager.users.${cfg.user} = {config, lib, ...}: let
      lazyvimConfig = "${config.xdg.configHome}/nvim/lazyvim.json";
    in {
      imports = [
        ../shared/shell.nix
        ../shared/utils/theme.nix
        ../shared/whmconfig.nix
      ];

      _module.args.inputs = plugins;

      xdg.enable = true;
      utils.theme.appearance = "ssh";
      home.whmConfig.enable = false;
      home.whmConfig.link = {
        nvim = true;
        tmux = true;
      };
      programs.neovim.extraPackages = [pkgs.stdenv.cc];
      programs.tmux.extraConfig = lib.mkBefore ''
        source-file "${root + /terminal/tmux.conf}"
        bind r source-file "${config.xdg.configHome}/tmux/tmux.conf"
        set -ag update-environment " WHM_APPEARANCE"
      '';
      programs.zsh.initContent = lib.mkOrder 2090 ''
        unalias whmupdate
      '';
      home.file.".whm_shell".source = root;
      home.file.".vimrc".source = root + /editor/vimrc;
      xdg.configFile.nvim = {
        source = nvimConfig + /editor/nvim;
        recursive = true;
      };
      home.activation.seedLazyVimSettings = lib.hm.dag.entryAfter ["linkGeneration"] ''
        if [[ ! -e ${lib.escapeShellArg lazyvimConfig} && ! -L ${lib.escapeShellArg lazyvimConfig} ]]; then
          run ${pkgs.coreutils}/bin/cp --no-clobber ${root + /editor/nvim/lazyvim.json} ${lib.escapeShellArg lazyvimConfig}
        fi
      '';
    };
  };
}
