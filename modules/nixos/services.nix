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
      # rootless: ユーザー権限で dockerd を動かす (docker グループ = 実質 root を廃止)
      # DOCKER_HOST=unix://$XDG_RUNTIME_DIR/docker.sock が自動で設定される
      rootless = {
        enable = true;
        setSocketVariable = true;
        daemon.settings = settings;
      };

      # 旧 rootful デーモン: データ移行が終わるまで残す (sudo docker でのみ使用、
      # 起動時には立ち上げずソケット起動のみ)。移行後に enable = false にする。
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
