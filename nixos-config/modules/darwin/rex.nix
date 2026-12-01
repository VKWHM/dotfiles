{config, ...}: {
  home.whmConfig.rex = {
    enable = true;
    floats = true;
    nvimResume = true;
    roots = [config.home.homeDirectory];
  };
}
