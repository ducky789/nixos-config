{
  config,
  inputs,
  lib,
  pkgs,
  username,
  ...
}:
# Qubes OS風: 用途別の microVM (qemu/KVM) でアプリを動かし、
# waypipe で niri に個別ウィンドウとして表示する。
#   起動:   qube-run <vm> <command...>   例) qube-run untrusted firefox
#   ブラウザ: Mod+B = personal VM, リンク = disp VM。ホストの Firefox は walker から
#   一覧:   microvm -l / systemctl status 'microvm@*'
# ウィンドウタイトルに "[<vm>] " が付き、niri/config.kdl の window-rule で色枠になる。
#
# sys-net (qubes.sysNet.enable): Wi-Fi カードを VFIO で sys-net VM に渡し、VPN もそこで張る。
# ホスト・各VM・Docker の通信はすべて ホスト → sys-net → (wg0) → Wi-Fi を通る。
#   Wi-Fi 設定: qube-run sys-net nm-connection-editor  (または alacritty -e nmtui)
#   無効にする (ホストに Wi-Fi を戻す): qubes.sysNet.enable = false; にして switch → 再起動
let
  cfg = config.qubes;

  # i: サブネット 10.88.<i>.0/24 と vsock CID (10+i) に使う
  # persist: false なら /home は tmpfs で、停止すると全部消える (使い捨て)
  # restricted: true ならローカルLAN/Docker等のプライベート宛てを遮断
  # keepassxc: true ならホストの KeePassXC とブラウザ連携する (qube-run がソケットを転送)
  qubes = {
    work = {
      i = 1;
      mem = 2000; # 2048 ちょうどだと QEMU が起動時に固まる (microvm.nix#171)
      vcpu = 4;
      persist = true;
      restricted = false;
      keepassxc = true;
    };
    personal = {
      i = 2;
      mem = 2000; # 2048 ちょうどだと QEMU が起動時に固まる (microvm.nix#171)
      vcpu = 4;
      persist = true;
      restricted = false;
      keepassxc = true;
    };
    untrusted = {
      i = 3;
      mem = 1536;
      vcpu = 2;
      persist = true;
      restricted = true;
      keepassxc = false;
    };
    disp = {
      i = 4;
      mem = 2000; # 2048 ちょうどだと QEMU が起動時に固まる (microvm.nix#171)
      vcpu = 2;
      persist = false;
      restricted = true;
      keepassxc = false;
    };
  };

  sysNet = {
    i = 0; # ホスト 10.88.0.1 <-> sys-net 10.88.0.2, CID 10
    mem = 1024; # VFIO はゲストメモリを全部固定するので小さめ
    vcpu = 2;
    wifiPci = "0000:03:00.0"; # MediaTek MT7921 (IOMMU group 11 に単独)
    wifiModule = "mt7921e";
  };

  keyDir = "/var/lib/qubes";
  pubDir = "${keyDir}/pub"; # virtiofs で各VMに読み取り専用共有
  nmDir = "${keyDir}/sys-net/nm"; # sys-net の Wi-Fi 接続設定 (virtiofs で読み書き共有)
  journalDir = "${keyDir}/sys-net/journal";
  vpnDns = "10.2.0.1"; # wg0 (Proton) の DNS
  # ホストの KeePassXC ブラウザ連携ソケット → VM 内の転送先 (VM の user は uid 1000)
  kpxcSocket = "app/org.keepassxc.KeePassXC/org.keepassxc.KeePassXC.BrowserServer";
  kpxcGuestSock = "/run/user/1000/kpxc.sock";

  # Firefox の共通設定 (ホストの home-manager と共有)。VM では mozilla.cfg の pref() で
  # user.js と同じく起動のたびに値を設定し直す
  firefox = import ../firefox-settings.nix;

  hostIp = q: "10.88.${toString q.i}.1";
  guestIp = q: "10.88.${toString q.i}.2";
  cid = q: 10 + q.i;
  mac = q: "02:00:00:88:00:${lib.fixedWidthString 2 "0" (lib.toHexString q.i)}";

  # 全VM共通: ネットワーク (ホストの vm-<name> と point-to-point)、vsock SSH、GUI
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
        vsock.ssh.enable = true; # ホストから ssh vsock/<cid> で入る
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

      # sshd は vsock 経由のみ (ネットワーク側には開けない)
      services.openssh = {
        openFirewall = false;
        authorizedKeysFiles = [ "/mnt/qubes-keys/authorized_keys" ];
        settings = {
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          PermitRootLogin = "no";
          AllowUsers = [ "user" ];
          StreamLocalBindUnlink = "yes"; # waypipe の -R ソケット再利用
        };
      };

      users.users.user = {
        isNormalUser = true;
        uid = 1000;
      };
      systemd.tmpfiles.rules = [ "d /home/user 0700 user users -" ];

      hardware.graphics.enable = true; # llvmpipe (ソフトウェア描画)
      fonts.packages = with pkgs; [
        noto-fonts
        noto-fonts-cjk-sans
        noto-fonts-color-emoji
      ];
      environment.systemPackages = with pkgs; [
        waypipe
        alacritty # llvmpipe (ソフトウェアGL) で動く
      ];
    };

  # アプリ用VM
  mkGuest =
    name: q:
    { pkgs, ... }:
    {
      imports = [ (mkBase name q) ];

      microvm.volumes = lib.optional q.persist {
        image = "home.img"; # /var/lib/microvms/<vm>/home.img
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
          # KeePassXC と連携しない VM には KeePassXC の拡張を入れない
          ExtensionSettings = firefox.extensionSettings (
            lib.optionals (!q.keepassxc) [ "keepassxc-browser@keepassxc.org" ]
          );
        };
        # keepassxc-proxy は $XDG_RUNTIME_DIR/<kpxcSocket> に接続する。
        # そこから qube-run が転送したホストのソケット (kpxcGuestSock) へリンクを張る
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

  # sys-net: Wi-Fi カード + NetworkManager + VPN。ホストからの通信を NAT して外に出す。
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
          # ゲストのログをホストに残す: sudo journalctl -D /var/lib/qubes/sys-net/journal/*
          proto = "virtiofs";
          tag = "journal";
          source = journalDir;
          mountPoint = "/var/log/journal";
        }
      ];
      services.journald.storage = "persistent";

      hardware.enableRedistributableFirmware = true; # mt7921 のファームウェア

      # eth0 = ホスト側リンク, wlan0 = Wi-Fi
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

      # ホスト (10.88.0.0/24) からの通信だけを NAT して転送。外から内側への新規接続は不可。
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
          iptables -w -A sysnet-fwd -i eth0 ! -o eth0 -j ACCEPT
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
        networkmanagerapplet # nm-connection-editor
        iw
      ];
    };

  appNames = lib.attrNames qubes;
  kpxcNames = lib.attrNames (lib.filterAttrs (_: q: q.keepassxc) qubes);

  # ランチャー (walker) とリンクの関連付け (modules/nixos/mime.nix) 用: qube-firefox-<vm>.desktop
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

      # KeePassXC 連携: ホストのブラウザ連携ソケットを VM に転送する常駐 ssh。
      # アプリの ssh に -R を付けると、アプリを閉じたときに転送も消えるので別にする
      if [[ $kpxc_vms == *" $vm "* ]] && ! systemctl --user --quiet is-active "qube-kpxc-$vm.service"; then
        systemd-run --user --quiet --collect --unit "qube-kpxc-$vm" \
          ssh "''${ssh_opts[@]}" -N \
          -o ExitOnForwardFailure=yes -o ServerAliveInterval=10 -o ServerAliveCountMax=3 \
          -R "${kpxcGuestSock}:''${XDG_RUNTIME_DIR:?}/${kpxcSocket}" \
          "user@vsock/$cid" || echo "qube-run: KeePassXC の転送を開始できませんでした" >&2
      fi

      rc=0
      # --secctx: niri が「制限付きクライアント」として扱い、画面キャプチャ・仮想入力・
      # layer-shell・クリップボード監視などの特権プロトコルを VM から見えなくする
      waypipe --secctx "qube.$vm" --title-prefix "[$vm] " ssh "''${ssh_opts[@]}" "user@vsock/$cid" \
        "$(printf '%q ' "$@")" || rc=$? # ssh は引数を空白連結するのでクォートして渡す

      # 使い捨てVM: 最後のアプリが閉じたら停止 (= tmpfs の中身ごと消える)
      if [ "$vm" = disp ] && ! pgrep -f -- "--title-prefix \[disp\] " >/dev/null; then
        systemctl stop "microvm@$vm.service"
      fi
      exit "$rc"
    '';
  };

  restricted = lib.attrNames (lib.filterAttrs (_: q: q.restricted) qubes);
  # アプリVMの通信の出口: sys-net があればそこ、なければホストの外向きIF
  uplink = if cfg.sysNet.enable then "-o vm-sys-net" else "! -o vm-+";
in
{
  imports = [ inputs.microvm.nixosModules.host ];

  options.qubes.sysNet.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Wi-Fi と VPN を sys-net VM に隔離する";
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

      environment.systemPackages = [ qube-run ] ++ map firefoxDesktop appNames;

      # ホスト側: タップに IP を振る (NetworkManager には触らせない)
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
            # ホストの既定経路を sys-net に向ける
            ++ lib.optional (name == "sys-net") "${pkgs.iproute2}/bin/ip route replace default via ${guestIp q} dev vm-${name}";
          };
        }
      ) allVms;

      networking.nat = {
        enable = true;
        internalIPs = [ "10.88.0.0/16" ];
      };

      # VM↔VM、VM→ホスト を遮断。restricted なVMはプライベート宛ても遮断。
      # sys-net からホスト・アプリVMへの新規接続も遮断 (戻りパケットのみ許可)。
      # (Docker が FORWARD の既定を DROP にするので、許可も明示する)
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

      # ホスト→VM 用 SSH 鍵 (vsock 経由でのみ使う)
      system.activationScripts.qubes-ssh-key = ''
        install -d -m 0700 -o ${username} -g users ${keyDir}
        install -d -m 0755 -o root -g root ${pubDir}
        if [ ! -e ${keyDir}/id_ed25519 ]; then
          ${pkgs.openssh}/bin/ssh-keygen -q -t ed25519 -N "" -C qubes -f ${keyDir}/id_ed25519
          chown ${username}:users ${keyDir}/id_ed25519 ${keyDir}/id_ed25519.pub
        fi
        install -m 0644 -o root -g root ${keyDir}/id_ed25519.pub ${pubDir}/authorized_keys
      '';

      # sam がパスワード無しで qube を起動/停止できるように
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
      # ホストでは Wi-Fi ドライバを読み込まない (起動直後に VPN 外へ漏れるのも防ぐ)
      boot.blacklistedKernelModules = [ sysNet.wifiModule ];

      # DNS は VPN の DNS 固定 (NetworkManager には書き換えさせない)
      networking.networkmanager.dns = "none";
      networking.nameservers = [ vpnDns ];

      # 既存の Wi-Fi 接続設定を初回だけ sys-net 用にコピー
      # interface-name=wlo1 などホストのIF名への紐付けは VM 内 (wlan0) で一致しないので外す
      system.activationScripts.qubes-sys-net-nm = ''
        install -d -m 0755 -o root -g root ${keyDir}/sys-net
        install -d -m 0755 -o root -g root ${journalDir}
        if [ ! -d ${nmDir} ]; then
          install -d -m 0700 -o root -g root ${nmDir}
          cp -a /etc/NetworkManager/system-connections/. ${nmDir}/ 2>/dev/null || true
        fi
        ${pkgs.gnused}/bin/sed -i '/^interface-name=/d' ${nmDir}/*.nmconnection 2>/dev/null || true
      '';

      # サスペンド中に VFIO の Wi-Fi が壊れないよう、sys-net を止めてから寝て、復帰後に起動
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
