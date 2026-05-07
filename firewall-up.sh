#!/bin/sh
set -eu

BRIDGE="virbr-tor"
HOST_IP="10.99.0.1"
TRANS_PORT=9040
DNS_PORT=5353

if [ ! -d "/sys/class/net/$BRIDGE" ]; then
    echo "firewall-up: bridge $BRIDGE missing — is the libvirt network up?" >&2
    exit 1
fi

# Belt-and-suspenders IPv6 disable on the bridge (no v6 leaks possible)
echo 1 > "/proc/sys/net/ipv6/conf/$BRIDGE/disable_ipv6" 2>/dev/null || true

# Idempotent: tear down any prior instance before re-applying
nft delete table inet tor_vm 2>/dev/null || true

nft -f - <<EOF
table inet tor_vm {
    chain prerouting {
        type nat hook prerouting priority -100; policy accept;
        meta nfproto ipv6 iifname "$BRIDGE" drop
        iifname "$BRIDGE" ip daddr $HOST_IP udp dport 53 redirect to :$DNS_PORT
        iifname "$BRIDGE" udp dport 53 redirect to :$DNS_PORT
        iifname "$BRIDGE" meta l4proto tcp redirect to :$TRANS_PORT
    }
    chain input {
        type filter hook input priority -10; policy accept;
        meta nfproto ipv6 iifname "$BRIDGE" drop
        iifname "$BRIDGE" udp dport 67 accept
        iifname "$BRIDGE" tcp dport $TRANS_PORT accept
        iifname "$BRIDGE" udp dport $DNS_PORT accept
        iifname "$BRIDGE" ip protocol icmp drop
        iifname "$BRIDGE" counter drop
    }
    chain forward {
        type filter hook forward priority -10; policy accept;
        meta nfproto ipv6 iifname "$BRIDGE" drop
        meta nfproto ipv6 oifname "$BRIDGE" drop
        iifname "$BRIDGE" counter drop
        oifname "$BRIDGE" counter drop
    }
}
EOF
