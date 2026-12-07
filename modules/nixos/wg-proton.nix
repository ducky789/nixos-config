# Proton VPN for wg-quick: inside sys-net when enabled, else on the host (see qubes.nix)
keyFile: {
  address = [ "10.2.0.2/32" ];
  privateKeyFile = keyFile;
  dns = [ "10.2.0.1" ];
  peers = [
    {
      publicKey = "7FslkahrdLwGbv4QSX5Cft5CtQLmBUlpWC382SSF7Hw=";
      allowedIPs = [
        "0.0.0.0/0"
        "::/0"
      ];
      endpoint = "103.125.235.19:51820";
    }
  ];
}
