{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;
  rex-agents = pkgs.fetchFromGitHub {
    owner = "JohnWJ-co";
    repo = "pi-rex-agents";
    rev = "5511b0e77df8a594c44049767b7f680ad016c222";
    hash = "sha256-xiLzDXNkKWSOuV577SEOuSK+UEKDLF4AaHVFh+jSO5M=";
  };
  cfg = config.home.whmConfig;
in
  mkIf (cfg.enable) {
    programs.pi-coding-agent = {
      enable = true;
      settings = {
        packages = [
          "git:github.com/otahontas/pi-coding-agent-catppuccin"
          "npm:pi-auto-theme"
          "npm:pi-diet-ripgrep"
          "npm:pi-nvim"
          "npm:@upstash/context7-pi"
        ] ++ lib.optional pkgs.stdenv.hostPlatform.isDarwin (toString rex-agents);
      };
    };
  }
