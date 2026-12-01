{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.home.whmConfig.rex;
  root = ../../../../terminal/rex;
  inherit (lib) escapeShellArg;
  configDir = "${config.xdg.configHome}/rex";
  checkoutDir = "${config.home.homeDirectory}/${config.home.whmConfig.dotDir}/terminal/rex";
  worktrunkCache = "${config.xdg.dataHome}/whm-rex/rex-worktrunk";
  sources = builtins.fromJSON (builtins.readFile (root + "/sources.json"));
  profile = {
    mac_keys = pkgs.stdenv.hostPlatform.isDarwin;
    inherit (cfg) roots hosts floats;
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
    floats = lib.mkEnableOption "reusable Git and scratch floats";
    nvimResume = lib.mkEnableOption "Neovim Program Resume in Rex";
  };

  config = lib.mkIf cfg.enable {
    home.activation.checkRexLinks = lib.hm.dag.entryBefore ["checkLinkTargets"] ''
      checkRexLink() {
        local path="$1" legacy="$2" source relative revision
        if [[ ! -e "$path" && ! -L "$path" ]]; then
          return
        fi
        if [[ -L "$path" ]] && source=$(readlink -- "$path"); then
          relative="''${path#"$HOME/"}"
          if [[ "$source" == "${builtins.storeDir}/"*-home-manager-files/"$relative" ]]; then
            return
          fi
          if [[ "$path" == */plugins/rex-worktrunk ]]; then
            revision="''${source#"$legacy/"}"
            if [[ "$source" == "$legacy/"* && "$revision" =~ ^[0-9a-f]{40}$ ]]; then
              return
            fi
          elif [[ "$source" == "$legacy" ]]; then
            return
          fi
        fi
        errorEcho "Existing Rex configuration at $path is not a managed link."
        exit 1
      }

      checkRexLink ${escapeShellArg "${configDir}/init.lua"} ${escapeShellArg "${checkoutDir}/init.lua"}
      checkRexLink ${escapeShellArg "${configDir}/whm"} ${escapeShellArg "${checkoutDir}/whm"}
      checkRexLink ${escapeShellArg "${configDir}/plugins/rex-worktrunk"} ${escapeShellArg worktrunkCache}
      # Home Manager matches forced targets by prefix.
      checkRexLink ${escapeShellArg "${configDir}/whm_profile.lua"} ""
      ${lib.optionalString cfg.nvimResume ''
        checkRexLink ${escapeShellArg "${configDir}/whm-nvim-resume"} ""
      ''}
    '';

    xdg.configFile = {
      "rex/init.lua" = {
        source = root + "/init.lua";
        force = true;
      };
      "rex/whm" = {
        source = root + "/whm";
        force = true;
      };
      "rex/whm_profile.lua".text = "return assert(rex.json.decode(${builtins.toJSON (builtins.toJSON profile)}))";
      "rex/plugins/rex-worktrunk" = {
        source = pkgs.fetchFromGitHub sources.rex-worktrunk;
        force = true;
      };
    } // lib.optionalAttrs cfg.nvimResume {
      "rex/whm-nvim-resume".text = "${profile.nvim_session_dir}\n";
    };
    home.packages = with pkgs; [fzf jq worktrunk];
  };
}
