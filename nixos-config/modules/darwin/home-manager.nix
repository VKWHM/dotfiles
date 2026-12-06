{
  config,
  pkgs,
  lib,
  home-manager,
  inputs,
  ...
}: let
  user = "vkwhm";
  fontsFiles = import ../shared/fonts.nix pkgs;
  whatsappAppId = 310633997;
  masAppIds = lib.concatMapStringsSep " " toString (lib.attrValues config.homebrew.masApps);
in {
  system.primaryUser = user;
  # It me
  users.users.${user} = {
    name = "${user}";
    home = "/Users/${user}";
    isHidden = false;
    shell = pkgs.zsh;
  };
  fonts.packages = fontsFiles;
  homebrew = {
    enable = true;
    casks = pkgs.callPackage ./casks.nix {};
    brews = pkgs.callPackage ./brews.nix {};
    onActivation = {
      # cleanup = "uninstall";
      autoUpdate = false;
      extraEnv = {
        HOMEBREW_BUNDLE_MAS_SKIP = masAppIds;
        NONINTERACTIVE = "1";
        SUDO_ASKPASS = "/usr/bin/false";
      };
    };

    # These app IDs are from using the mas CLI app
    # mas = mac app store
    # https://github.com/mas-cli/mas
    #
    # $ nix shell nixpkgs#mas
    # $ mas search <app name>
    #
    # If you have previously added these apps to your Mac App Store profile (but not installed them on this system),
    # you may receive an error message "Redownload Unavailable with This Apple ID".
    # This message is safe to ignore. (https://github.com/dustinlyons/nixos-config/issues/83)
    masApps = {
      # "1password" = 1333542190;
      # "wireguard" = 1451685025;
      # "micorosoft-word" = 462054704;
      "goodnotes" = 1444383602;
      "xcode" = 497799835;
      "bitwarden" = 1352778147;
      "nextdns" = 1464122853;
      "whatsapp" = whatsappAppId;
      "telegram" = 747648890;
    };
  };

  system.activationScripts.homebrew.text = lib.mkBefore (lib.optionalString (config.homebrew.enable && masAppIds != "") ''
    # Keep App Store installs in the existing privileged activation.
    mas_user_uid="$(id -u ${lib.escapeShellArg user})"
    mas_user_gid="$(id -g ${lib.escapeShellArg user})"
    run_mas() {
      launchctl asuser "$mas_user_uid" env \
        SUDO_USER=${lib.escapeShellArg user} SUDO_UID="$mas_user_uid" SUDO_GID="$mas_user_gid" \
        ${lib.getExe pkgs.mas} "$@"
    }

    installed_mas_apps="$(run_mas list)"
    whatsapp_bundle="/Applications/WhatsApp.app"
    for app_id in ${masAppIds}; do
      if grep -Eq "^[[:space:]]*''${app_id}[[:space:]]" <<< "$installed_mas_apps"; then
        continue
      fi
      # mas can miss an installed WhatsApp bundle when Spotlight has not indexed it.
      if [[ "$app_id" == ${toString whatsappAppId} && -s "$whatsapp_bundle/Contents/_MASReceipt/receipt" ]] &&
        [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$whatsapp_bundle/Contents/Info.plist" 2>/dev/null)" == net.whatsapp.WhatsApp ]]; then
        continue
      fi
      run_mas install "$app_id" || run_mas get "$app_id"
    done
    unset -f run_mas
  '');

  # Enable home-manager
  home-manager = {
    useGlobalPkgs = true;
    extraSpecialArgs = {
      inherit inputs;
      user = {
        name = user;
        home = "/Users/${user}";
      };
    };
    backupFileExtension = "hmbck";
    users.${user} = {
      pkgs,
      config,
      lib,
      ...
    }: {
      imports = [
        ./apps.nix
        ./rex.nix
        # Shared
        ../shared/whmconfig.nix
        ../shared/shell.nix
        ../shared/utils/theme.nix
      ];
      home.stateVersion = "24.11";
      home.whmConfig = {
        enable = true;
        link.tmux = true;
        link.nvim = true;
        link.vim = true;
        link.wezterm = false;
        rex = {
          enable = true;
          floats = true;
          nvimResume = true;
        };
      };
      utils.theme.appearance = "auto";
      # programs = {} // import ../shared/home-manager.nix { inherit config pkgs lib; };

      # # Marked broken Oct 20, 2022 check later to remove this
      # # https://github.com/nix-community/home-manager/issues/3344
      # manual.manpages.enable = false;
    };
  };
}
