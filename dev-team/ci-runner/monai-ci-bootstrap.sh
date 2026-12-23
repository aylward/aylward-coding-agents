#!/usr/bin/env bash
# Run ONCE as root inside the monai-ci distro, after `wsl --import` and after
# copying this folder in (see README.md). Installs packages, the unprivileged
# `runner` user, the egress proxy + firewall, the GitHub Actions runner binary
# and the systemd units. Does not register the runner and stores no secrets.
#
# Usage (as root, from the folder holding these files):
#   bash monai-ci-bootstrap.sh
set -euo pipefail

RUNNER_VERSION="${RUNNER_VERSION:-2.339.1}"
HERE="$(cd "$(dirname "$0")" && pwd)"

[ "$(id -u)" -eq 0 ] || { echo "run as root" >&2; exit 1; }
[ -r /etc/wsl.conf ] && grep -q 'enabled=false' /etc/wsl.conf || {
  echo "install wsl.conf first (automount/interop must be off) and restart the distro" >&2; exit 1; }

export DEBIAN_FRONTEND=noninteractive
apt-get update
# No compilers: nothing in CI may build from source. libgl1/libglib2.0-0 are
# the VTK/PyVista runtime libraries; xvfb gives headless OpenGL.
apt-get install -y --no-install-recommends \
  ca-certificates curl git git-lfs tinyproxy nftables python3 python3-venv \
  libgl1 libglib2.0-0 libxrender1 xvfb jq tar gzip procps

# Unprivileged runner user: no sudo, no password, no docker group.
id runner >/dev/null 2>&1 || useradd --create-home --shell /bin/bash runner
passwd -l runner >/dev/null
install -d -o runner -g runner /home/runner/monai-physio/{data,output,network_weights}
install -d -o runner -g runner /home/runner/actions-runner

# uv for the runner user (standalone installer from the allowed hosts).
runuser -u runner -- bash -c 'curl -fsSL https://astral.sh/uv/install.sh | sh' || {
  echo "uv installer needs astral.sh: install uv manually as runner or add the host" >&2; exit 1; }
echo 'export PATH="$HOME/.local/bin:$PATH"' >> /home/runner/.profile

# Actions runner binary.
cd /home/runner/actions-runner
if [ ! -x ./run.sh ]; then
  curl -fsSL -o runner.tar.gz \
    "https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz"
  tar xzf runner.tar.gz && rm runner.tar.gz
  chown -R runner:runner /home/runner/actions-runner
  ./bin/installdependencies.sh
fi
# Make `uv` visible to job steps (the runner reads .path).
echo "/home/runner/.local/bin:/usr/lib/wsl/lib:/usr/local/bin:/usr/bin:/bin" > /home/runner/actions-runner/.path
chown runner:runner /home/runner/actions-runner/.path

# Proxy + firewall + units.
install -d /etc/tinyproxy /etc/monai-ci /opt/monai-ci
install -m 0644 "$HERE/tinyproxy.conf" /etc/tinyproxy/tinyproxy.conf
install -m 0644 "$HERE/allowed-domains.txt" /etc/tinyproxy/allowed-domains.txt
install -m 0755 "$HERE/monai-ci-firewall.sh" /opt/monai-ci/monai-ci-firewall.sh
install -m 0755 "$HERE/monai-ci-runner-loop.sh" /opt/monai-ci/monai-ci-runner-loop.sh
install -m 0644 "$HERE/monai-ci-firewall.service" /etc/systemd/system/monai-ci-firewall.service
install -m 0644 "$HERE/monai-ci-runner.service" /etc/systemd/system/monai-ci-runner.service
chmod 0700 /etc/monai-ci

systemctl daemon-reload
systemctl enable --now tinyproxy monai-ci-firewall.service

cat <<'MSG'

Bootstrap done. Not started: monai-ci-runner.service (needs the PAT).
Next, as root:
  install -m 0600 /dev/stdin /etc/monai-ci/pat    # paste PAT, then Ctrl-D
  systemctl enable --now monai-ci-runner.service
Then verify isolation with: bash verify-isolation.sh
MSG
