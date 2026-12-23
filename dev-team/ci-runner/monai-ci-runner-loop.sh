#!/usr/bin/env bash
# Run by monai-ci-runner.service as root. Keeps one clean runner registered
# for upstream Project-MONAI/monai-physio and wipes the job workspace between
# jobs. The runner process itself always runs as the unprivileged user `runner`.
#
# Credentials (root-only, never readable by jobs):
#   /etc/monai-ci/pat   PAT or GitHub App token that may mint repository runner
#                       registration tokens (repo admin on upstream). Used per
#                       job to register an --ephemeral runner.
#
# Without /etc/monai-ci/pat this script exits: a one-time registration token
# only supports a single ephemeral job. See README.md "Persistent fallback".
set -euo pipefail

REPO="Project-MONAI/monai-physio"
LABELS="self-hosted,Linux,X64,gpu"
RUNNER_DIR=/home/runner/actions-runner
PROXY="http://127.0.0.1:8888"

[ -r /etc/monai-ci/pat ] || { echo "missing /etc/monai-ci/pat" >&2; exit 1; }

while true; do
  # Mint a short-lived registration token (root, through the proxy).
  token="$(curl -fsS -x "$PROXY" -X POST \
      -H "Authorization: Bearer $(cat /etc/monai-ci/pat)" \
      -H "Accept: application/vnd.github+json" \
      "https://api.github.com/repos/${REPO}/actions/runners/registration-token" \
      | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')"

  # Fresh workspace, no state from the previous job.
  rm -rf "${RUNNER_DIR}/_work" "${RUNNER_DIR}/.runner" "${RUNNER_DIR}/.credentials" "${RUNNER_DIR}/.credentials_rsaparams"
  install -d -o runner -g runner "${RUNNER_DIR}/_work"

  runuser -u runner -- env \
      HTTP_PROXY="$PROXY" HTTPS_PROXY="$PROXY" http_proxy="$PROXY" https_proxy="$PROXY" \
      NO_PROXY=localhost,127.0.0.1 \
      "${RUNNER_DIR}/config.sh" --unattended --ephemeral --replace \
        --url "https://github.com/${REPO}" --token "$token" \
        --name "monai-ci-wsl-$(hostname)" --labels "$LABELS" --work _work
  unset token

  # Blocks until exactly one job has run, then the ephemeral runner exits.
  runuser -u runner -- env \
      HTTP_PROXY="$PROXY" HTTPS_PROXY="$PROXY" http_proxy="$PROXY" https_proxy="$PROXY" \
      NO_PROXY=localhost,127.0.0.1 \
      "${RUNNER_DIR}/run.sh" || echo "runner exited $?" >&2

  # Kill anything the job left behind.
  pkill -KILL -u runner || true
  sleep 5
done
