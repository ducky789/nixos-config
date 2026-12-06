{ pkgs, ... }:

{
  programs.firefox = {
    enable = true;
    profiles.default = {
      settings = {
        "sidebar.verticalTabs" = true;
        "sidebar.visibility" = "always-show";
        "sidebar.main.tools" = "history,bookmarks";
        "browser.newtabpage.activity-stream.showSponsored" = false;
        "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
        "dom.webgpu.enabled" = true;
        "dom.webgpu.unsafe-powerful-device.enabled" = true;
        "gfx.webrender.all" = true;
        # passwords/passkeys are handled by KeePassXC
        "signon.rememberSignons" = false;
        # Toolbar layout; reset on every start, so edit here rather than via "Customize Toolbar"
        "browser.uiCustomization.state" = builtins.toJSON {
          placements = {
            nav-bar = [
              "sidebar-button"
              "back-button"
              "forward-button"
              "stop-reload-button"
              "urlbar-container"
              # Firefox re-adds this with vertical tabs if missing (at the end, leaving a gap)
              "vertical-spacer"
              "keepassxc-browser_keepassxc_org-browser-action"
              "_d7742d87-e61d-4b78-b8a1-b469842139fa_-browser-action" # Vimium
              "unified-extensions-button"
            ];
            unified-extensions-area = [ ];
            widget-overflow-fixed-list = [ ];
            toolbar-menubar = [ "menubar-items" ];
            TabsToolbar = [ ];
            vertical-tabs = [ "tabbrowser-tabs" ];
            PersonalToolbar = [ "personal-bookmarks" ];
          };
          # mark known widgets as seen so Firefox doesn't re-add them to nav-bar
          seen = [
            "reset-pbm-toolbar-button"
            "developer-button"
            "screenshot-button"
            "ai-window-toggle"
            "smartwindow-group-tabs-button"
            "keepassxc-browser_keepassxc_org-browser-action"
            "_d7742d87-e61d-4b78-b8a1-b469842139fa_-browser-action"
          ];
          dirtyAreaCache = [ ];
          currentVersion = 28;
          newElementCount = 0;
        };
      };
      search = {
        force = true;
        default = "ddg";
      };
    };
    # extension ID -> AMO slug; IDs are fixed by each extension's manifest
    policies.ExtensionSettings =
      builtins.mapAttrs
        (_: slug: {
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";
          installation_mode = "force_installed";
        })
        {
          "keepassxc-browser@keepassxc.org" = "keepassxc-browser";
          "{d7742d87-e61d-4b78-b8a1-b469842139fa}" = "vimium-ff";
        };
  };

  # GNOME apps; default handlers are set in modules/nixos/mime.nix
  home.packages = with pkgs; [
    amberol
    loupe
    papers
    showtime
  ];
}
