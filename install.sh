#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "install.sh must be run as root" >&2
    exit 1
fi

STAGE="$(cd "$(dirname "$0")" && pwd)"

if ! id tor >/dev/null 2>&1; then
    echo "install.sh: user 'tor' not found — install the 'tor' package first" >&2
    exit 1
fi

if ! command -v virsh >/dev/null 2>&1; then
    echo "install.sh: 'virsh' not found — install libvirt first" >&2
    exit 1
fi

if ! command -v nft >/dev/null 2>&1; then
    echo "install.sh: 'nft' not found — install nftables first" >&2
    exit 1
fi

install -m 0644 "$STAGE/tor-vm.service" /etc/systemd/system/tor-vm.service
install -m 0644 "$STAGE/torrc-vm"        /etc/tor/torrc-vm

install -d -m 0755 /usr/local/lib/tor-vm
install -m 0755 "$STAGE/firewall-up.sh"   /usr/local/lib/tor-vm/firewall-up.sh
install -m 0755 "$STAGE/firewall-down.sh" /usr/local/lib/tor-vm/firewall-down.sh

# Stop the service if it's running — we're about to pull the bridge out from
# under it.
if systemctl is-active --quiet tor-vm.service; then
    systemctl stop tor-vm.service
fi

# Tear down any existing tor-vm network so we redefine from a clean slate.
if virsh net-info tor-vm >/dev/null 2>&1; then
    virsh net-destroy tor-vm 2>/dev/null || true
    virsh net-undefine tor-vm
fi

virsh net-define "$STAGE/network-tor-vm.xml"
virsh net-autostart tor-vm

systemctl daemon-reload

cat <<'EOF'

Installed. Next steps:

  systemctl enable --now tor-vm.service
  systemctl status tor-vm.service

Attach a guest to the network with virt-install:
  --network network=tor-vm

Or for an existing domain (edit XML):
  <interface type='network'>
    <source network='tor-vm'/>
    <model type='virtio'/>
  </interface>

Verify from inside a guest after boot:
  curl https://check.torproject.org/api/ip
EOF
