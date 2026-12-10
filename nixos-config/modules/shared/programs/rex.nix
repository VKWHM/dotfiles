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
  sources = builtins.fromJSON (builtins.readFile (root + "/sources.json"));
  fingers = pkgs.buildGoModule {
    pname = "rex-fingers";
    version = "0.5.0";
    src = pkgs.fetchFromGitHub sources.rex-fingers;
    vendorHash = "sha256-UOIehihuKwGSGWnvMIqVUIQ4MJLRGvmKs9fpfwGXFp8=";
    nativeCheckInputs = [pkgs.unixtools.hexdump];
    postInstall = ''
      cp -R lua "$out/lua"
    '';
  };
  plugins = {
    rex-fingers = fingers;
    rex-worktrunk = pkgs.fetchFromGitHub sources.rex-worktrunk;
  };
  whm-ui = pkgs.rustPlatform.buildRustPackage {
    pname = "whm-ui";
    version = "0.1.0";
    src = root + "/whm-ui";
    cargoLock.lockFile = root + "/whm-ui/Cargo.lock";
  };
  profile = {
    mac_keys = pkgs.stdenv.hostPlatform.isDarwin;
    hints_binary = "${configDir}/plugins/rex-fingers/bin/rex-fingers";
    command_output = "${configDir}/whm/command_output.py";
    python = "${pkgs.python3}/bin/python3";
    picker_binary = "${whm-ui}/bin/whm-pick";
    picker_native = cfg.nativePickers;
    picker_appearance = config.utils.theme.appearance;
    picker_palettes = import ../utils/catppuccin.nix;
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
    floats = lib.mkEnableOption "the floating utility launcher";
    nativePickers = lib.mkEnableOption "the Rex command palette for repository pickers";
    nvimResume = lib.mkEnableOption "Neovim Program Resume in Rex";
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = builtins.pathExists (root + "/whm/keymap.lua");
        message = "Rex requires terminal/rex/whm/keymap.lua in the flake source. Add it to the Git index before building from a checkout.";
      }
    ];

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
          if [[ "$path" == */plugins/* ]]; then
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
      ${lib.concatMapStringsSep "\n" (
        name: "checkRexLink ${escapeShellArg "${configDir}/plugins/${name}"} ${escapeShellArg "${config.xdg.dataHome}/whm-rex/${name}"}"
      ) (builtins.attrNames plugins)}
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
    } // lib.optionalAttrs cfg.nvimResume {
      "rex/whm-nvim-resume".text = "${profile.nvim_session_dir}\n";
    } // lib.mapAttrs' (name: source: lib.nameValuePair "rex/plugins/${name}" {
      inherit source;
      force = true;
    }) plugins;
    home.packages = with pkgs; [
      fzf
      jq
      worktrunk
      whm-ui
    ];
  };
}
