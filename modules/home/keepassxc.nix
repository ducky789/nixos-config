{ config, pkgs, ... }:

# KeePassXC with browser integration, so passkeys (WebAuthn) are stored in the KDBX.
# Enabling this also adds keepassxc to programs.firefox.nativeMessagingHosts (host Firefox);
# for the work/personal VMs, qube-run forwards the browser socket into them.
# Note: keepassxc.ini becomes a read-only store link; change settings here, not in the GUI.
{
  programs.keepassxc = {
    enable = true;
    settings = {
      Browser = {
        Enabled = true;
        # home-manager installs the native messaging manifests; stop KeePassXC rewriting them
        UpdateBinaryPath = false;
        SearchInAllDatabases = true;
      };
      General = {
        # keep the previous version next to the database on every save
        BackupBeforeSave = true;
        BackupFilePathPattern = "{DB_FILENAME}.old.kdbx";
      };
      # Act as the Secret Service (org.freedesktop.secrets) in place of gnome-keyring
      # (disabled in modules/nixos/desktop.nix). Which group is exposed is chosen per
      # database: Database Settings > Secret Service Integration.
      FdoSecrets = {
        Enabled = true;
        ShowNotification = true;
        # ask before handing an entry to a new app / before an app deletes one
        ConfirmAccessItem = true;
        ConfirmDeleteItem = true;
        # if the database is locked when an app asks, show the unlock dialog
        UnlockBeforeSearch = true;
      };
      # Load SSH keys stored in entries into ssh-agent (programs.ssh.startAgent in
      # modules/nixos/desktop.nix) while the database is unlocked. Per entry:
      # attach the private key, then pick it in the entry's "SSH Agent" tab.
      SSHAgent.Enabled = true;
      Security = {
        LockDatabaseIdle = true;
        LockDatabaseIdleSeconds = 600;
        LockDatabaseScreenLock = true;
        ClearClipboardTimeout = 10;
      };
      # Live in the eww systray (eww/eww.yuck tray-window); the close button hides to tray
      GUI = {
        ShowTrayIcon = true;
        MinimizeToTray = true;
        MinimizeOnClose = true;
        MinimizeOnStartup = true;
      };
    };
  };

  # Started as a user service instead of programs.keepassxc.autostart (XDG autostart):
  # Qt only uses the StatusNotifierItem tray if the watcher (eww's systray) already exists
  # when KeePassXC starts, so wait for it; otherwise the window could not hide to the tray.
  systemd.user.services.keepassxc = {
    Unit = {
      Description = "KeePassXC password manager";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStartPre = pkgs.writeShellScript "wait-for-systray" ''
        for _ in $(seq 60); do
          ${pkgs.systemd}/bin/busctl --user status org.kde.StatusNotifierWatcher >/dev/null 2>&1 && exit 0
          sleep 0.5
        done
        exit 0 # start anyway after 30s, just without a tray
      '';
      # don't depend on the session having imported SSH_AUTH_SOCK
      Environment = [ "SSH_AUTH_SOCK=%t/ssh-agent" ];
      ExecStart = "${config.programs.keepassxc.package}/bin/keepassxc";
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
