{config, lib, pkgs, ...}: let
  root = ../../../terminal/rex;
  sources = builtins.fromJSON (builtins.readFile (root + "/sources.json"));
  plugins = lib.mapAttrs' (name: source:
    lib.nameValuePair "rex/plugins/${name}" {source = pkgs.fetchFromGitHub source;}) sources;
  fzf-rex = pkgs.buildGoModule {
    pname = "fzf-rex";
    version = "unstable-8ad82b1";
    src = pkgs.fetchFromGitHub {
      owner = "tru2dagame";
      repo = "fzf-rex";
      rev = "8ad82b1c83145f166d8cc1b4532cd192b0fb163a";
      hash = "sha256-mafYeyXeE0tDE0ewFjLYdGAQbJj1PZvx4/xMuk7rDL0=";
    };
    vendorHash = null;
    subPackages = ["cmd/fzf-rex"];
  };
in {
  xdg.configFile = plugins // {
    "rex/init.lua".source = root + "/init.lua";
    "rex/whm".source = root + "/whm";
  };
  home.sessionPath = ["${config.home.homeDirectory}/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS"];
  home.packages = [fzf-rex];
  programs.zsh.initContent = lib.mkOrder 1500 ''
    if [[ -n $REX_SESSION ]]; then
      eval "$(${fzf-rex}/bin/fzf-rex --rex-zsh)"
    fi
  '';
}
