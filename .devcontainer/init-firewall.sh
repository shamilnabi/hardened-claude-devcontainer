#!/bin/bash
set -euo pipefail

# Hosts that may be reached on TCP/443 (resolved once, when the script runs).
ALLOWED_DOMAINS=(
  "pypi.org"
  "files.pythonhosted.org"
  "openrouter.ai"
  "registry.npmjs.org"
  "marketplace.visualstudio.com"
  "vscode.blob.core.windows.net"
  "vscode.download.prss.microsoft.com"
  "update.code.visualstudio.com"
)

# TCP ports reachable inside the Compose network (postgres, ...). The network
# also contains the host's bridge gateway, so these ports are reachable on
# the host too.
INTERNAL_PORTS=(5432)

IPSET=allowed-domains
IPSET_TMP=allowed-domains.tmp

for tool in iptables iptables-restore ip6tables-restore ipset dig ip curl timeout; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "ERROR: '${tool}' is missing; the container is NOT firewalled" >&2
    exit 1
  }
done

# 1. Lock down. Replaces the filter tables atomically; a failure here leaves
#    the previous rules in place.
ipset create "$IPSET" hash:net -exist
iptables-restore <<EOF
*filter
:INPUT DROP [0:0]
:FORWARD DROP [0:0]
:OUTPUT DROP [0:0]
:INTERNAL - [0:0]
-A INPUT -i lo -j ACCEPT
-A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
-A OUTPUT -o lo -j ACCEPT
-A OUTPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
-A OUTPUT -j INTERNAL
-A OUTPUT -p tcp --dport 443 -m set --match-set $IPSET dst -j ACCEPT
-A OUTPUT -j REJECT --reject-with icmp-admin-prohibited
COMMIT
EOF
ip6tables-restore <<EOF
*filter
:INPUT DROP [0:0]
:FORWARD DROP [0:0]
:OUTPUT DROP [0:0]
-A INPUT -i lo -j ACCEPT
-A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
-A OUTPUT -o lo -j ACCEPT
-A OUTPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
COMMIT
EOF
echo "Firewall engaged: everything dropped except loopback traffic"

# 2. Fill the allowlist. The new addresses go into a temporary set that is
#    swapped in atomically; on failure the previous allowlist stays in effect.
ipset create "$IPSET_TMP" hash:net -exist
ipset flush "$IPSET_TMP"
for domain in "${ALLOWED_DOMAINS[@]}"; do
  echo "Resolving ${domain}..."
  ips=$(dig +noall +answer +time=3 +tries=3 A "$domain" | awk '$4 == "A" {print $5}' || true)
  if [ -z "$ips" ]; then
    echo "ERROR: no IPv4 address found for ${domain}" >&2
    exit 1
  fi
  while read -r ip; do
    if [[ ! "$ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
      echo "ERROR: invalid IPv4 address '${ip}' for ${domain}" >&2
      exit 1
    fi
    ipset add "$IPSET_TMP" "$ip" -exist
  done <<< "$ips"
done
ipset swap "$IPSET_TMP" "$IPSET"
ipset destroy "$IPSET_TMP"

# 3. Internal network: the listed TCP ports inside the Compose network only.
dev=$(ip -4 route show default | awk '{for (i = 1; i <= NF; i++) if ($i == "dev") { print $(i + 1); exit }}')
if [ -z "$dev" ]; then
  echo "ERROR: no IPv4 default route; internal network stays blocked" >&2
  exit 1
fi
subnet=$(ip -4 route show dev "$dev" proto kernel | awk 'NR == 1 { print $1 }')
if [ -z "$subnet" ]; then
  echo "ERROR: network of interface ${dev} not found; internal network stays blocked" >&2
  exit 1
fi
ports=$(IFS=,; echo "${INTERNAL_PORTS[*]}")
iptables -A INTERNAL -d "$subnet" -p tcp -m multiport --dports "$ports" -j ACCEPT
echo "Network ${subnet} on ${dev}: TCP ${ports} allowed"

# 4. Verify. A check that does not behave as expected aborts with an error.
echo "Verifying firewall..."
if timeout 3 bash -c 'exec 3<>/dev/tcp/1.1.1.1/443' 2>/dev/null; then
  echo "ERROR: reached 1.1.1.1:443 directly; egress is NOT filtered" >&2
  exit 1
fi
if dig +short +time=2 +tries=1 @1.1.1.1 example.com 2>/dev/null | grep -q .; then
  echo "ERROR: reached external DNS server 1.1.1.1; egress is NOT filtered" >&2
  exit 1
fi
if ! curl -s --connect-timeout 10 --max-time 30 -o /dev/null https://openrouter.ai; then
  echo "ERROR: openrouter.ai is not reachable through the allowlist" >&2
  exit 1
fi
if dig +short example.com 2>/dev/null | grep -q '^[0-9]'; then
  echo "WARNING: arbitrary names still resolve through Docker's embedded DNS; DNS tunnelling remains possible" >&2
fi
echo "Firewall configuration complete"