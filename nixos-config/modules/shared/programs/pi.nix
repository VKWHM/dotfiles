{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkIf;
  pi-nvim = pkgs.fetchFromGitHub {
    owner = "carderne";
    repo = "pi-nvim";
    rev = "2432a5030bd2bf0826714581dfcb35bb322ead9d";
    hash = "sha256-jHo35cMmzHhmpg4+3Iazm2ViHwaf+qI4M6ly6iRZOUs=";
  };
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
      package = mkIf cfg.rex.enable (pkgs.callPackage ../../../../terminal/pi/package {});
      settings = {
        packages = [
          "git:github.com/otahontas/pi-coding-agent-catppuccin@0a415dacee3e1ba2971d8576a9d49201ca401a30"
          "npm:pi-auto-theme@1.1.1"
          "npm:pi-diet-ripgrep@0.1.3"
          (toString pi-nvim)
          "npm:@upstash/context7-pi@0.2.0"
        ] ++ lib.optional (cfg.rex.enable && cfg.rex.piWorkers) (toString rex-agents);
      };
    };
  }
