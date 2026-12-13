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

def vpn_status [] {
  if local_up { "ON" } else { "OFF" }
}

# poll and print only on change
mut last = ""
loop {
  let s = (vpn_status)
  if $s != $last {
    print $s
    $last = $s
  }
  sleep 5sec
}
