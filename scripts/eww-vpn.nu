#!/usr/bin/env nu

# wg-quick creates/removes the interface, and wireguard reports operstate "unknown",
# so check for an administratively up wg/tun interface instead
def local_up [] {
  ls /sys/class/net
  | get name
  | path basename
  | where {|i| $i =~ '^(wg|tun)' }
  # the interface can vanish between ls and open while wg-quick is tearing it down
  | where {|i| try { (open --raw $"/sys/class/net/($i)/flags" | str trim | into int) mod 2 == 1 } catch { false } }
  | is-not-empty
}

# with sys-net (qubes.nix), wg0 lives in the VM: check over vsock
def sysnet_up [] {
  if not ("/sys/class/net/vm-sys-net" | path exists) { return false }
  let r = (do {
    ^ssh -i /var/lib/qubes/id_ed25519 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=2 -o BatchMode=yes user@vsock/10 cat /sys/class/net/wg0/flags
  } | complete)
  if $r.exit_code != 0 { return false }
  try { ($r.stdout | str trim | into int) mod 2 == 1 } catch { false }
}

def vpn_status [] {
  if (local_up) or (sysnet_up) { "ON" } else { "OFF" }
}

# ip monitor can't see inside the VM, so poll and print only on change
mut last = ""
loop {
  let s = (vpn_status)
  if $s != $last {
    print $s
    $last = $s
  }
  sleep 5sec
}
