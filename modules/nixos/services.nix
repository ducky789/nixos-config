{ username, ... }:

{
  virtualisation.docker =
    let
      settings = {
        dns = [
          "1.1.1.1"
          "8.8.8.8"
        ];
        storage-driver = "overlay2";
      };
    in
    {
      # rootless: the docker group would be root-equivalent
      rootless = {
        enable = true;
        setSocketVariable = true;
        daemon.settings = settings;
      };

      # Old rootful daemon (socket-activated, sudo only): disable once its data is migrated
      enable = true;
      enableOnBoot = false;
      daemon.settings = settings;
    };

  services.syncthing = {
    enable = true;
    openDefaultPorts = true;
    user = username;
    group = "users";
    dataDir = "/home/${username}/.local/share/syncthing";
    configDir = "/home/${username}/.local/share/syncthing/config";
  };
}
