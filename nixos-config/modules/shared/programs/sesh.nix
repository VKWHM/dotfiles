{
  config,
  pkgs,
  lib,
  ...
}: {
  programs.sesh = {
    enable = config.home.whmConfig.link.tmux;
    enableAlias = true;
    enableTmuxIntegration = true;
    icons = true;
    tmuxKey = "S";
    settings = {
      blacklist = ["scratch"];
    };
  };
}
