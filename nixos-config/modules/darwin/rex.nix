{
  config,
  pkgs,
  ...
}: let
  dot_dir = "${config.home.homeDirectory}/${config.home.whmConfig.dotDir}";
in {
  home.whmConfig.rex = {
    enable = true;
    piResume = true;
    roots = [config.home.homeDirectory];
    tasks."${dot_dir}" = [
      {
        id = "diff-check";
        title = "Check Git diff";
        diagnostics = true;
        command = ["${pkgs.git}/bin/git" "diff" "--check" "HEAD"];
      }
    ];
  };
}
