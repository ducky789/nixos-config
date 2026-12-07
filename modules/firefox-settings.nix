# Firefox settings shared by the host (modules/home/apps.nix) and the VMs (modules/nixos/qubes.nix)
rec {
  prefs = {
    "sidebar.verticalTabs" = true;
    "sidebar.visibility" = "always-show";
    "sidebar.main.tools" = "history,bookmarks";
    "browser.newtabpage.activity-stream.showSponsored" = false;
    "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
    # Dark mode without relying on the desktop portal (the VMs have none)
    "ui.systemUsesDarkTheme" = 1;
    "layout.css.prefers-color-scheme.content-override" = 0; # web pages: dark
    "extensions.activeThemeID" = "proton-theme@mozilla.org"; # built-in "Classic themes > Gray"
    # No client-side decorations: Firefox's own shadow/outline would cover niri's border
    "browser.tabs.inTitlebar" = 0;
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

  # extension ID -> AMO slug; IDs are fixed by each extension's manifest
  extensions = {
    "keepassxc-browser@keepassxc.org" = "keepassxc-browser";
    "{d7742d87-e61d-4b78-b8a1-b469842139fa}" = "vimium-ff";
    # theme "Classic themes > Gray" (AMO-hosted, not built in); activated via extensions.activeThemeID
    "proton-theme@mozilla.org" = "firefox-proton";
  };

  # policies.ExtensionSettings; `except`: extension IDs to leave out
  extensionSettings =
    except:
    builtins.mapAttrs (_: slug: {
      install_url = "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";
      installation_mode = "force_installed";
    }) (removeAttrs extensions except);
}
