{ pkgs, ... }:

{
  # ホストの Firefox (walker の "Firefox")。Mod+B とリンクは VM 側 (modules/nixos/qubes.nix)。
  # 共通設定は modules/firefox-settings.nix
  programs.firefox =
    let
      firefox = import ../firefox-settings.nix;
    in
    {
      enable = true;
      profiles.default = {
        settings = firefox.prefs // {
          # VM (ソフトウェア描画) では意味がないのでホストだけ
          "dom.webgpu.enabled" = true;
          "dom.webgpu.unsafe-powerful-device.enabled" = true;
          "gfx.webrender.all" = true;
        };
        search = {
          force = true;
          default = "ddg";
        };
      };
      policies.ExtensionSettings = firefox.extensionSettings [ ];
    };

  # GNOME apps; default handlers are set in modules/nixos/mime.nix
  home.packages = with pkgs; [
    amberol
    loupe
    papers
    showtime
  ];
}
