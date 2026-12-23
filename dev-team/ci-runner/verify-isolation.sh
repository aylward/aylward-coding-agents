#!/usr/bin/env bash
# Run as root in the monai-ci distro after bootstrap. Every check must print OK.
# Probes run as the `runner` user, which is what workflow jobs execute as.
set -uo pipefail
fail=0
ok()   { echo "OK   $1"; }
bad()  { echo "FAIL $1"; fail=1; }
as_runner() { runuser -u runner -- "$@"; }

[ ! -e /mnt/c ] && ok "no /mnt/c" || bad "/mnt/c exists (automount on?)"
[ ! -e /mnt/d ] && ok "no /mnt/d" || bad "/mnt/d exists"
as_runner bash -c 'command -v cmd.exe powershell.exe' >/dev/null 2>&1 \
  && bad "Windows executables on PATH" || ok "no Windows interop on PATH"
as_runner sudo -n true >/dev/null 2>&1 && bad "runner has sudo" || ok "runner has no sudo"
as_runner test -r /etc/monai-ci/pat && bad "runner can read the PAT" || ok "PAT unreadable by runner"

# Direct egress must fail; only the proxy works.
as_runner curl -sS -m 8 -o /dev/null https://github.com >/dev/null 2>&1 \
  && bad "runner reached github.com directly" || ok "no direct egress for runner"
as_runner curl -sS -m 15 -x http://127.0.0.1:8888 -o /dev/null -w '%{http_code}\n' https://github.com 2>/dev/null | grep -q '^[23]' \
  && ok "github.com via proxy" || bad "github.com not reachable via proxy"
as_runner curl -sS -m 15 -x http://127.0.0.1:8888 -o /dev/null https://example.com >/dev/null 2>&1 \
  && bad "proxy allowed example.com (filter not deny-by-default)" || ok "proxy denies unlisted host"

# Private ranges (corporate network, Windows host) are unreachable even by the proxy.
gw="$(ip route | awk '/default/{print $3; exit}')"
curl -sS -m 5 -o /dev/null "http://${gw}/" >/dev/null 2>&1 && true
runuser -u tinyproxy -- curl -sS -m 5 -o /dev/null "http://${gw}/" >/dev/null 2>&1 \
  && bad "tinyproxy reached the Windows host ${gw}" || ok "proxy cannot reach private range (${gw})"

# GPU visible?
/usr/lib/wsl/lib/nvidia-smi -L >/dev/null 2>&1 && ok "GPU visible" || bad "nvidia-smi failed"

exit $fail
