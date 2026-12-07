{ config, lib, ... }:

{
  networking = {
    networkmanager.enable = true;

    # with sys-net (qubes.nix) the VPN runs inside the sys-net VM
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
