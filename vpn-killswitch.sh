#!/bin/sh
# Kill switch for the shared vpn network namespace.
#
# Runs once, after the WireGuard tunnel is up, and blocks every outgoing
# packet that isn't loopback, isn't sent through the tunnel and isn't the
# tunnel's own encrypted traffic to its endpoint. If the tunnel goes down
# later, the browser has no route out instead of falling back to the
# Docker bridge with the host's real IP.
set -eu

IFACE=${WG_IFACE:-wg0}
CHAIN=VPN_KILLSWITCH

wg show "$IFACE" >/dev/null

fwmark=$(wg show "$IFACE" fwmark)
endpoints=$(wg show "$IFACE" endpoints | awk '$2 != "(none)" { print $2 }')

if [ -z "$endpoints" ]; then
	echo "killswitch: no peer endpoints on $IFACE" >&2
	exit 1
fi

apply() {
	ipt=$1
	family=$2

	"$ipt" -N "$CHAIN" 2>/dev/null || "$ipt" -F "$CHAIN"
	"$ipt" -A "$CHAIN" -o lo -j RETURN
	"$ipt" -A "$CHAIN" -o "$IFACE" -j RETURN
	if [ "$fwmark" != "off" ]; then
		"$ipt" -A "$CHAIN" -m mark --mark "$fwmark" -j RETURN
	fi
	for ep in $endpoints; do
		port=${ep##*:}
		host=${ep%:*}
		case "$host" in
		\[*\]) [ "$family" = 6 ] || continue; host=${host#[}; host=${host%]} ;;
		*) [ "$family" = 4 ] || continue ;;
		esac
		"$ipt" -A "$CHAIN" -p udp -d "$host" --dport "$port" -j RETURN
	done
	"$ipt" -A "$CHAIN" -j REJECT
	"$ipt" -C OUTPUT -j "$CHAIN" 2>/dev/null || "$ipt" -I OUTPUT -j "$CHAIN"
}

apply iptables 4
# Without IPv6 in the namespace there is nothing to leak; otherwise fail closed.
if [ -e /proc/net/if_inet6 ]; then
	apply ip6tables 6
fi

echo "killswitch: active on $IFACE (fwmark=$fwmark, endpoints: $(echo $endpoints))"
