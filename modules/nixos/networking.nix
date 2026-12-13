{ ... }:

{
  networking = {
    networkmanager.enable = true;

    wg-quick.interfaces.wg0 = import ./wg-proton.nix "/etc/wireguard/proton-privatekey";

    firewall = {
      checkReversePath = false; # for VPN
      # Dev servers (Vite, Astro, misc), reachable from phones on the same LAN.
      # LAN traffic bypasses the VPN: wg-quick keeps the main table's LAN routes.
      allowedTCPPorts = [
        5173
        4321
        3000
      ];
    };
  };
}
