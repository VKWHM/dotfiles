{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.home.whmConfig.rex;
  root = ../../../../terminal/rex;
  sources = builtins.fromJSON (builtins.readFile (root + "/sources.json"));
  scry = pkgs.callPackage ./rex-scry.nix {};
  pi = config.programs.pi-coding-agent.package;
  profile = {
    mac_keys = pkgs.stdenv.hostPlatform.isDarwin;
    inherit (cfg) roots hosts tasks floats;
    pi_resume = cfg.piResume;
    pi_command =
      if config.programs.pi-coding-agent.enable && pi != null
      then lib.getExe pi
      else "pi";
    scry_command = if cfg.diagnostics then lib.getExe scry else null;
    nvim_session_dir =
      if cfg.nvimResume
      then "${config.xdg.stateHome}/nvim/osc7577"
      else null;
  };
in {
  options.home.whmConfig.rex = {
    enable = lib.mkEnableOption "Rex configuration for this development host";
    roots = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Absolute directories whose immediate Git checkouts are listed in Rex.";
    };
    hosts = lib.mkOption {
      type = lib.types.listOf (lib.types.attrsOf lib.types.str);
      default = [];
      description = "Named Rex servers and their endpoints.";
    };
    tasks = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf (lib.types.submodule {
        options = {
          id = lib.mkOption {type = lib.types.str;};
          title = lib.mkOption {type = lib.types.str;};
          command = lib.mkOption {type = lib.types.nonEmptyListOf lib.types.str;};
          diagnostics = lib.mkEnableOption "diagnostic capture for this task";
        };
      }));
      default = {};
      description = "Project tasks by absolute main checkout path.";
    };
    diagnostics = lib.mkEnableOption "the pinned Rex Scry diagnostics trial";
    floats = lib.mkEnableOption "reusable Git and scratch floats";
    piResume = lib.mkEnableOption "Rex resume for a plain Pi conversation";
    piWorkers = lib.mkEnableOption "the pinned Pi Rex worker extension";
    nvimResume = lib.mkEnableOption "Neovim Program Resume in Rex";
  };

  config = lib.mkIf cfg.enable {
    xdg.configFile = {
      "rex/init.lua".source = root + "/init.lua";
      "rex/whm".source = root + "/whm";
      "rex/whm_profile.lua".text = "return assert(rex.json.decode(${builtins.toJSON (builtins.toJSON profile)}))";
      "rex/plugins/rex-worktrunk".source = pkgs.fetchFromGitHub sources.rex-worktrunk;
    } // lib.optionalAttrs cfg.diagnostics {
      "rex/rex-scry.lua".source = "${scry}/share/rex/rex-scry.lua";
      "rex/nvim-scry".source = "${scry}/share/nvim";
    } // lib.optionalAttrs cfg.nvimResume {
      "rex/whm-nvim-resume".text = "${profile.nvim_session_dir}\n";
    };
    home.packages = (with pkgs; [fzf jq worktrunk]) ++ lib.optional cfg.diagnostics scry;
  };
}
