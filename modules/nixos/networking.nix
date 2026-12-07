{ config, lib, ... }:

{
  networking = {
    networkmanager.enable = true;

    # sys-net (qubes.nix) が有効なときは VPN も sys-net VM 側で張る
    wg-quick.interfaces.wg0 = lib.mkIf (!config.qubes.sysNet.enable) (
      import ./wg-proton.nix "/etc/wireguard/proton-privatekey"
    );

    firewall = {
      checkReversePath = false; # for VPN
      # Dev servers (Vite, Astro, misc)
      allowedTCPPorts = [
        5173
        4321
        3000
      ];
    };
  };
}
