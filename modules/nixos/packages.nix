{
  inputs,
  lib,
  pkgs,
  ...
}:

let
  system = pkgs.stdenv.hostPlatform.system;
in
{
  nixpkgs.config.allowUnfree = true;
  # obsidian is pinned to electron_42
  nixpkgs.config.permittedInsecurePackages = [ "electron-42.11.18" ];

  documentation.nixos.enable = false;

  environment.systemPackages = with pkgs; [
    inputs.awww.packages.${system}.awww
    eww
    just
    xwayland-satellite
    adwaita-icon-theme
    yaru-theme
    nautilus
    pulseaudio
    brightnessctl
    networkmanagerapplet # nm-connection-editor (Mod+Alt+N)

    (lib.hiPrio uutils-coreutils-noprefix)
    git # system-wide so root can manage /etc/nixos
    ripgrep
    fastfetch
    lm_sensors
    gcc
    steam-run
    wine64
    caligula
    libreoffice-fresh
    thunderbird
    # keepassxc lives in home-manager (modules/home/keepassxc.nix)
    # so its browser native-messaging manifest is installed declaratively
  ];

  programs.appimage = {
    enable = true;
    binfmt = true;
  };

  # For #!/bin/bash scripts
  systemd.tmpfiles.rules = [
    "L+ /bin/bash - - - - ${pkgs.bash}/bin/bash"
  ];
}
