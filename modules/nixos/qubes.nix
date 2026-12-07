{
  config,
  inputs,
  lib,
  pkgs,
  username,
  ...
}:
# Qubes OS-like: apps run in per-purpose microVMs (qemu/KVM), shown in niri via waypipe.
#   qube-run <vm> <command...>   e.g. qube-run disp firefox
#
# sys-net: the Wi-Fi card is passed to the sys-net VM (VFIO), which also runs the VPN.
# All traffic (host, VMs, Docker) goes host -> sys-net -> wg0 -> Wi-Fi.
#   Wi-Fi settings: qube-run sys-net nm-connection-editor
#   To give Wi-Fi back to the host: qubes.sysNet.enable = false, switch, reboot
#
# tor: only the VM's tor daemon can reach the network, so a compromised
# Tor Browser cannot bypass Tor.
let
  cfg = config.qubes;

  # i: subnet 10.88.<i>.0/24 and vsock CID 10+i
  # persist: false = /home on tmpfs, wiped on stop
  # restricted: block private destinations (LAN, Docker, ...)
  # keepassxc: browser integration with the host's KeePassXC
  # tor: Tor Browser, with all non-tor egress blocked
  qubes = {
    work = {
      i = 1;
      mem = 2000; # exactly 2048 hangs QEMU at boot (microvm.nix#171)
      vcpu = 4;
      persist = true;
      restricted = false;
      keepassxc = true;
    };
    personal = {
      i = 2;
      mem = 2000; # exactly 2048 hangs QEMU at boot (microvm.nix#171)
      vcpu = 4;
      persist = true;
      restricted = false;
      keepassxc = true;
    };
    tor = {
      i = 3;
      mem = 2000; # exactly 2048 hangs QEMU at boot (microvm.nix#171)
      vcpu = 4;
      persist = false;
      restricted = true;
      keepassxc = false;
      tor = true;
    };
    disp = {
      i = 4;
      mem = 2000; # exactly 2048 hangs QEMU at boot (microvm.nix#171)
      vcpu = 4;
      persist = false;
      restricted = true;
      keepassxc = false;
    };
  };

  sysNet = {
    i = 0;
    mem = 1024; # VFIO pins all guest memory
    vcpu = 2;
    wifiPci = "0000:03:00.0"; # MediaTek MT7921, alone in its IOMMU group
    wifiModule = "mt7921e";
  };

  keyDir = "/var/lib/qubes";
  pubDir = "${keyDir}/pub";
  nmDir = "${keyDir}/sys-net/nm";
  journalDir = "${keyDir}/sys-net/journal";
  vpnDns = "10.2.0.1";
  kpxcSocket = "app/org.keepassxc.KeePassXC/org.keepassxc.KeePassXC.BrowserServer";
  kpxcGuestSock = "/run/user/1000/kpxc.sock";

  firefox = import ../firefox-settings.nix;

  hostIp = q: "10.88.${toString q.i}.1";
  guestIp = q: "10.88.${toString q.i}.2";
  cid = q: 10 + q.i;
  mac = q: "02:00:00:88:00:${lib.fixedWidthString 2 "0" (lib.toHexString q.i)}";

  mkBase =
    name: q:
    { pkgs, ... }:
    {
      system.stateVersion = "26.05";
      networking.hostName = name;

      microvm = {
        hypervisor = "qemu";
        inherit (q) mem vcpu;
        vsock.cid = cid q;
        vsock.ssh.enable = true;
        interfaces = [
          {
            type = "tap";
            id = "vm-${name}";
            mac = mac q;
            tap.vhost = true;
          }
        ];
        shares = [
          {
            proto = "virtiofs";
            tag = "ro-store";
            source = "/nix/store";
            mountPoint = "/nix/.ro-store";
          }
          {
            proto = "virtiofs";
            tag = "qubes-keys";
            source = pubDir;
            mountPoint = "/mnt/qubes-keys";
            readOnly = true;
          }
        ];
      };

      # vsock only
      services.openssh = {
        openFirewall = false;
        authorizedKeysFiles = [ "/mnt/qubes-keys/authorized_keys" ];
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "no";
          AllowUsers = [ "user" ];
          StreamLocalBindUnlink = "yes"; # reuse -R sockets
        };
      };

      users.users.user = {
        isNormalUser = true;
        uid = 1000;
      };
      systemd.tmpfiles.rules = [ "d /home/user 0700 user users -" ];

      hardware.graphics.enable = true; # llvmpipe
      fonts.packages = with pkgs; [
        noto-fonts
        noto-fonts-cjk-sans
        noto-fonts-color-emoji
      ];
      environment.systemPackages = with pkgs; [
        waypipe
        alacritty
      ];
    };

  mkGuest =
    name: q:
    { pkgs, ... }:
    {
      imports = [ (mkBase name q) ] ++ lib.optional (q.tor or false) torGuest;

      microvm.volumes = lib.optional q.persist {
        image = "home.img";
        mountPoint = "/home";
        size = 8192;
      };

      networking.useNetworkd = true;
      networking.useDHCP = false;
      systemd.network.networks."10-eth" = {
        matchConfig.MACAddress = mac q;
        address = [ "${guestIp q}/24" ];
        gateway = [ (hostIp q) ];
        dns = [
          vpnDns
          "1.1.1.1"
        ];
      };

      environment.sessionVariables.MOZ_ENABLE_WAYLAND = "1";
      programs.firefox = {
        enable = true;
        autoConfig = lib.concatStrings (
          lib.mapAttrsToList (n: v: "pref(${builtins.toJSON n}, ${builtins.toJSON v});\n") firefox.prefs
        );
        policies = {
          SearchEngines.Default = "DuckDuckGo";
          ExtensionSettings = firefox.extensionSettings (
            lib.optionals (!q.keepassxc) [ "keepassxc-browser@keepassxc.org" ]
          );
        };
        # keepassxc-proxy connects to $XDG_RUNTIME_DIR/<kpxcSocket>; link it to the
        # host socket that qube-run forwards to kpxcGuestSock
        nativeMessagingHosts.packages = lib.optional q.keepassxc pkgs.keepassxc;
      };
      systemd.user.tmpfiles.rules = lib.optional q.keepassxc "L %t/${kpxcSocket} - - - - ${kpxcGuestSock}";
      environment.systemPackages = with pkgs; [
        nautilus
        papers
        loupe
        xdg-utils
      ];
    };

  torGuest =
    { pkgs, ... }:
    let
      tor-browser = pkgs.writeShellScriptBin "tor-browser" ''
        # use the system tor instead of launching the bundled one
        export TOR_PROVIDER=none TOR_SOCKS_HOST=127.0.0.1 TOR_SOCKS_PORT=9150
        exec ${pkgs.tor-browser}/bin/tor-browser "$@"
      '';
    in
    {
      services.tor = {
        enable = true;
        client.enable = true;
        client.socksListenAddress = {
          addr = "127.0.0.1";
          port = 9150; # Tor Browser's default
        };
      };

      # Only the tor daemon may leave the VM (DNS included). The firewall starts
      # before the network, so nothing leaks during boot.
      networking.firewall.extraCommands = ''
        ip46tables -w -D OUTPUT -j tor-only 2>/dev/null || true
        ip46tables -w -F tor-only 2>/dev/null || ip46tables -w -N tor-only
        ip46tables -w -A tor-only -o lo -j RETURN
        ip46tables -w -A tor-only -m owner --uid-owner tor -j RETURN
        ip46tables -w -A tor-only -j REJECT
        ip46tables -w -I OUTPUT 1 -j tor-only
      '';
      networking.firewall.extraStopCommands = ''
        ip46tables -w -D OUTPUT -j tor-only 2>/dev/null || true
      '';

      environment.systemPackages = [ tor-browser ];
    };

  sysNetGuest =
    { pkgs, ... }:
    {
      imports = [ (mkBase "sys-net" sysNet) ];

      microvm.devices = [
        {
          bus = "pci";
          path = sysNet.wifiPci;
        }
      ];
      microvm.shares = [
        {
          proto = "virtiofs";
          tag = "wireguard";
          source = "/etc/wireguard";
          mountPoint = "/mnt/wireguard";
          readOnly = true;
        }
        {
          proto = "virtiofs";
          tag = "nm-connections";
          source = nmDir;
          mountPoint = "/etc/NetworkManager/system-connections";
        }
        {
          # read on the host: sudo journalctl -D /var/lib/qubes/sys-net/journal/*
          proto = "virtiofs";
          tag = "journal";
          source = journalDir;
          mountPoint = "/var/log/journal";
        }
      ];
      services.journald.storage = "persistent";

      hardware.enableRedistributableFirmware = true;

      # eth0: link to the host, wlan0: Wi-Fi
      networking.usePredictableInterfaceNames = false;
      networking.useDHCP = false;
      networking.interfaces.eth0.ipv4.addresses = [
        {
          address = guestIp sysNet;
          prefixLength = 24;
        }
      ];
      networking.networkmanager = {
        enable = true;
        unmanaged = [ "interface-name:eth0" ];
      };
      networking.wg-quick.interfaces.wg0 = import ./wg-proton.nix "/mnt/wireguard/proton-privatekey";
      systemd.services.wg-quick-wg0.unitConfig.RequiresMountsFor = [ "/mnt/wireguard" ];

      # Kill switch: forward from the host to wg0 only, so nothing leaves while the VPN is down
      networking.nat = {
        enable = true;
        internalInterfaces = [ "eth0" ];
      };
      networking.firewall = {
        enable = true;
        checkReversePath = false; # for VPN
        extraCommands = ''
          iptables -w -D FORWARD -j sysnet-fwd 2>/dev/null || true
          iptables -w -F sysnet-fwd 2>/dev/null || iptables -w -N sysnet-fwd
          iptables -w -I FORWARD 1 -j sysnet-fwd
          iptables -w -A sysnet-fwd -i eth0 -o wg0 -j ACCEPT
          iptables -w -A sysnet-fwd -o eth0 -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
          iptables -w -A sysnet-fwd -j DROP
        '';
        extraStopCommands = ''
          iptables -w -D FORWARD -j sysnet-fwd 2>/dev/null || true
          iptables -w -F sysnet-fwd 2>/dev/null || true
          iptables -w -X sysnet-fwd 2>/dev/null || true
        '';
      };

      users.users.user.extraGroups = [ "networkmanager" ];
      environment.systemPackages = with pkgs; [
        networkmanagerapplet
        iw
      ];
    };

  appNames = lib.attrNames qubes;
  kpxcNames = lib.attrNames (lib.filterAttrs (_: q: q.keepassxc) qubes);
  dispNames = lib.attrNames (lib.filterAttrs (_: q: !q.persist) qubes);

  # for walker and modules/nixos/mime.nix
  firefoxDesktop =
    vm:
    pkgs.makeDesktopItem {
      name = "qube-firefox-${vm}";
      desktopName = "Firefox [${vm}]";
      genericName = "Web Browser (${vm} VM)";
      exec = "qube-run ${vm} firefox %U";
      icon = "${pkgs.firefox}/share/icons/hicolor/128x128/apps/firefox.png";
      categories = [
        "Network"
        "WebBrowser"
      ];
      mimeTypes = [
        "text/html"
        "x-scheme-handler/http"
        "x-scheme-handler/https"
      ];
    };
  torBrowserDesktop =
    vm:
    pkgs.makeDesktopItem {
      name = "qube-tor-browser-${vm}";
      desktopName = "Tor Browser [${vm}]";
      genericName = "Web Browser (${vm} VM)";
      exec = "qube-run ${vm} tor-browser";
      icon = "${pkgs.tor-browser}/share/icons/hicolor/128x128/apps/tor-browser.png";
      categories = [
        "Network"
        "WebBrowser"
      ];
    };
  torNames = lib.attrNames (lib.filterAttrs (_: q: q.tor or false) qubes);
  allVms = qubes // lib.optionalAttrs cfg.sysNet.enable { sys-net = sysNet; };
  allNames = lib.attrNames allVms;

  qube-run = pkgs.writeShellApplication {
    name = "qube-run";
    runtimeInputs = with pkgs; [
      openssh
      waypipe
      systemd
      procps
    ];
    text = ''
      declare -A cid_of
      kpxc_vms=" ${lib.concatStringsSep " " kpxcNames} "
      disp_vms=" ${lib.concatStringsSep " " dispNames} "
      ${lib.concatMapStringsSep "\n" (n: "cid_of[${n}]=${toString (cid allVms.${n})}") allNames}

      if [ $# -lt 2 ] || [ -z "''${cid_of[$1]:-}" ]; then
        echo "usage: qube-run <${lib.concatStringsSep "|" allNames}> <command...>" >&2
        exit 1
      fi
      vm=$1
      shift
      cid=''${cid_of[$vm]}
      ssh_opts=(
        -i ${keyDir}/id_ed25519
        -o StrictHostKeyChecking=no
        -o UserKnownHostsFile=/dev/null
        -o LogLevel=ERROR
        -o ConnectTimeout=3
      )

      systemctl start "microvm@$vm.service"
      for _ in $(seq 1 60); do
        if ssh "''${ssh_opts[@]}" "user@vsock/$cid" true 2>/dev/null; then
          break
        fi
        sleep 1
      done

      # Forward the host's KeePassXC socket with a separate ssh, so that it
      # outlives the app's session
      if [[ $kpxc_vms == *" $vm "* ]] && ! systemctl --user --quiet is-active "qube-kpxc-$vm.service"; then
        systemd-run --user --quiet --collect --unit "qube-kpxc-$vm" \
          ssh "''${ssh_opts[@]}" -N \
          -o ExitOnForwardFailure=yes -o ServerAliveInterval=10 -o ServerAliveCountMax=3 \
          -R "${kpxcGuestSock}:''${XDG_RUNTIME_DIR:?}/${kpxcSocket}" \
          "user@vsock/$cid" || echo "qube-run: could not forward KeePassXC" >&2
      fi

      rc=0
      # --secctx: niri hides privileged protocols (screencopy, virtual input,
      # layer-shell, clipboard monitoring) from the VM
      waypipe --secctx "qube.$vm" --title-prefix "[$vm] " ssh "''${ssh_opts[@]}" "user@vsock/$cid" \
        "$(printf '%q ' "$@")" || rc=$? # ssh joins args with spaces

      # Stop a disposable VM (wiping it) once its last app closes
      if [[ $disp_vms == *" $vm "* ]] && ! pgrep -f -- "--title-prefix \[$vm\] " >/dev/null; then
        systemctl stop "microvm@$vm.service"
      fi
      exit "$rc"
    '';
  };

  restricted = lib.attrNames (lib.filterAttrs (_: q: q.restricted) qubes);
  uplink = if cfg.sysNet.enable then "-o vm-sys-net" else "! -o vm-+";
in
{
  imports = [ inputs.microvm.nixosModules.host ];

  options.qubes.sysNet.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Isolate Wi-Fi and the VPN in the sys-net VM";
  };

  config = lib.mkMerge [
    {
      microvm.vms =
        lib.mapAttrs (name: q: {
          config = mkGuest name q;
          autostart = false;
        }) qubes
        // lib.optionalAttrs cfg.sysNet.enable {
          sys-net = {
            config = sysNetGuest;
            autostart = true;
          };
        };

      environment.systemPackages = [
        qube-run
      ]
      ++ map firefoxDesktop (lib.subtractLists torNames appNames)
      ++ map torBrowserDesktop torNames;

      networking.networkmanager.unmanaged = [ "interface-name:vm-*" ];
      systemd.services = lib.mapAttrs' (
        name: q:
        lib.nameValuePair "qube-net-${name}" {
          description = "Host address for microVM ${name}";
          after = [ "microvm-tap-interfaces@${name}.service" ];
          bindsTo = [ "microvm-tap-interfaces@${name}.service" ];
          wantedBy = [ "microvm-tap-interfaces@${name}.service" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = [
              "${pkgs.iproute2}/bin/ip addr replace ${hostIp q}/24 dev vm-${name}"
            ]
            ++ lib.optional (name == "sys-net") "${pkgs.iproute2}/bin/ip route replace default via ${guestIp q} dev vm-${name}";
          };
        }
      ) allVms;

      networking.nat = {
        enable = true;
        internalIPs = [ "10.88.0.0/16" ];
      };

      # Block VM<->VM, VM->host and new connections from sys-net. Allows are explicit
      # because Docker sets the FORWARD policy to DROP.
      networking.firewall.extraCommands = ''
        iptables -w -D FORWARD -j qubes-fwd 2>/dev/null || true
        iptables -w -F qubes-fwd 2>/dev/null || iptables -w -N qubes-fwd
        iptables -w -I FORWARD 1 -j qubes-fwd
        iptables -w -A qubes-fwd -o vm-+ -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
        ${lib.concatMapStrings (name: ''
          iptables -w -A qubes-fwd -i vm-${name} -d ${vpnDns} -p udp --dport 53 -j ACCEPT
          iptables -w -A qubes-fwd -i vm-${name} -d ${vpnDns} -p tcp --dport 53 -j ACCEPT
          iptables -w -A qubes-fwd -i vm-${name} -d 10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,169.254.0.0/16,100.64.0.0/10 -j DROP
        '') restricted}
        ${lib.concatMapStrings (name: ''
          iptables -w -A qubes-fwd -i vm-${name} ${uplink} -j ACCEPT
        '') appNames}
        iptables -w -A qubes-fwd -i vm-+ -j DROP
        iptables -w -A qubes-fwd -o vm-+ -j DROP
        iptables -w -I nixos-fw 1 -i vm-+ -m conntrack ! --ctstate ESTABLISHED,RELATED -j nixos-fw-log-refuse
      '';
      networking.firewall.extraStopCommands = ''
        iptables -w -D FORWARD -j qubes-fwd 2>/dev/null || true
        iptables -w -F qubes-fwd 2>/dev/null || true
        iptables -w -X qubes-fwd 2>/dev/null || true
      '';

      system.activationScripts.qubes-ssh-key = ''
        install -d -m 0700 -o ${username} -g users ${keyDir}
        install -d -m 0755 -o root -g root ${pubDir}
        if [ ! -e ${keyDir}/id_ed25519 ]; then
          ${pkgs.openssh}/bin/ssh-keygen -q -t ed25519 -N "" -C qubes -f ${keyDir}/id_ed25519
          chown ${username}:users ${keyDir}/id_ed25519 ${keyDir}/id_ed25519.pub
        fi
        install -m 0644 -o root -g root ${keyDir}/id_ed25519.pub ${pubDir}/authorized_keys
      '';

      security.polkit.enable = true;
      security.polkit.extraConfig = ''
        polkit.addRule(function(action, subject) {
          if (action.id == "org.freedesktop.systemd1.manage-units" &&
              subject.user == "${username}" &&
              /^microvm@(${lib.concatStringsSep "|" allNames})\.service$/.test(action.lookup("unit")) &&
              ["start", "stop", "restart"].indexOf(action.lookup("verb")) >= 0) {
            return polkit.Result.YES;
          }
        });
      '';
    }

    (lib.mkIf cfg.sysNet.enable {
      # Wi-Fi belongs to sys-net; also stops the host leaking outside the VPN at boot
      boot.blacklistedKernelModules = [ sysNet.wifiModule ];

      networking.networkmanager.dns = "none";
      networking.nameservers = [ vpnDns ];

      # Copy existing Wi-Fi connections once, dropping host interface names (wlo1 != wlan0)
      system.activationScripts.qubes-sys-net-nm = ''
        install -d -m 0755 -o root -g root ${keyDir}/sys-net
        install -d -m 0755 -o root -g root ${journalDir}
        if [ ! -d ${nmDir} ]; then
          install -d -m 0700 -o root -g root ${nmDir}
          cp -a /etc/NetworkManager/system-connections/. ${nmDir}/ 2>/dev/null || true
        fi
        ${pkgs.gnused}/bin/sed -i '/^interface-name=/d' ${nmDir}/*.nmconnection 2>/dev/null || true
      '';

      # VFIO Wi-Fi breaks across suspend, so stop sys-net first
      systemd.services."microvm@sys-net".serviceConfig.TimeoutStopSec = 15;
      powerManagement.powerDownCommands = ''
        ${pkgs.systemd}/bin/systemctl stop microvm@sys-net.service || true
      '';
      powerManagement.resumeCommands = ''
        ${pkgs.systemd}/bin/systemctl start --no-block microvm@sys-net.service
      '';
    })
  ];
}
