# Proton VPN (WireGuard) の wg-quick 設定。
# sys-net を使うときは sys-net VM 内で、使わないときはホストで有効になる (qubes.nix 参照)。
# 引数 keyFile: 秘密鍵のパス (ホストでは /etc/wireguard、sys-net ではその共有先)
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
