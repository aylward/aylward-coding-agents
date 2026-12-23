#!/usr/bin/env bash
# Loads the egress rules for the CI distro. Run by monai-ci-firewall.service
# at boot (root). Idempotent.
#
# Model:
#   runner (jobs)   -> may reach only the local tinyproxy on 127.0.0.1:8888
#   tinyproxy       -> may reach the DNS resolver and the public internet, never
#                      private (RFC1918/link-local/CGNAT) ranges, i.e. not the
#                      corporate network and not the Windows host
#   everyone else   -> unchanged (root for setup/apt)
set -euo pipefail

resolver="$(awk '/^nameserver/{print $2; exit}' /etc/resolv.conf)"
[ -n "$resolver" ] || { echo "no nameserver in /etc/resolv.conf" >&2; exit 1; }

nft -f - <<EOF
table inet monai_ci
delete table inet monai_ci
table inet monai_ci {
  chain output {
    type filter hook output priority 0; policy accept;

    oif "lo" meta skuid "runner" tcp dport 8888 accept
    oif "lo" meta skuid "runner" drop
    meta skuid "runner" drop

    meta skuid "tinyproxy" ip daddr $resolver udp dport 53 accept
    meta skuid "tinyproxy" ip daddr $resolver tcp dport 53 accept
    meta skuid "tinyproxy" ip daddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 169.254.0.0/16, 100.64.0.0/10 } drop
    meta skuid "tinyproxy" ip6 daddr { fc00::/7, fe80::/10 } drop
  }
}
EOF
echo "monai_ci firewall loaded (resolver $resolver)"
