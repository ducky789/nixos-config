{ pkgs, ... }:

{
  # Host Firefox; Mod+B and links open in the VMs (modules/nixos/qubes.nix)
  programs.firefox =
    let
      firefox = import ../firefox-settings.nix;
    in
    {
      enable = true;
      profiles.default = {
        settings = firefox.prefs // {
          # host only: useless with the VMs' software rendering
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
