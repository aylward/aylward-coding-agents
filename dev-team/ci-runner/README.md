# Isolated WSL2 CI runner (upstream monai-physio)

Replaces the unisolated Windows host runner. Serves only `nightly-health` and
`gpu-tests` on `Project-MONAI/monai-physio`, labels
`self-hosted, Linux, X64, gpu`. Nothing here has been run; review first.

## Isolation model

| Layer | Control |
| --- | --- |
| VM boundary | Dedicated standard Windows user `ci-runner`. WSL2 VMs are per-user, so its VM, kernel and distro are separate from yours. |
| Host files | Distro has `automount` and `interop` off: no `/mnt/c`, no Windows executables. Host ACLs also deny `ci-runner` your folders (checked by step 1). |
| Privileges | Jobs run as `runner`: no sudo, no password, no PAT access. |
| Network | `runner` may reach only a local allow-list proxy (tinyproxy, deny by default). The proxy cannot reach RFC1918/link-local/CGNAT ranges, so not the NVIDIA network and not the Windows host. |
| State | `--ephemeral` runner re-registered per job; `_work` wiped between jobs. |
| Secret | A PAT in `/etc/monai-ci/pat` (root, 0600) mints registration tokens. Jobs cannot read it. |
| Resources | `ci-runner`'s own `.wslconfig` caps RAM/CPUs. |

Accepted residual risks: the GPU is shared with your session (a job can starve
or crash it); `/home/runner/monai-physio/{data,output,network_weights}` persist
across jobs, so a malicious job could poison cached data for later runs of the
same two workflows; the PAT, if over-scoped, is the highest-value target.
Never run fork-PR code here (the workflows exclude it).

## Steps

1. **You, elevated PowerShell:** `.\1-host-setup.ps1` (creates `ci-runner`,
   copies these files to `C:\ProgramData\monai-ci`, audits ACLs). Fix any
   ACL warning it prints before continuing.
2. **As `ci-runner`:**
   `runas /user:ci-runner /profile "powershell -NoProfile -ExecutionPolicy Bypass -File C:\ProgramData\monai-ci\2-import-distro.ps1"`
   then `wsl -d monai-ci -u root -- bash /root/ci-runner/monai-ci-bootstrap.sh`
   (run both as `ci-runner`; the second command needs a signed-in `ci-runner`
   shell, e.g. `runas /user:ci-runner /profile cmd`).
3. **Create the PAT** (you): a fine-grained token on `Project-MONAI/monai-physio`
   with only *Administration: read and write* (repository runners). It needs
   admin rights on the upstream repo; if you only have write, ask an upstream
   admin to create it, or use the fallback below. Install it in the distro:
   `wsl -d monai-ci -u root -- bash -c 'install -m 0600 /dev/stdin /etc/monai-ci/pat'`
   and paste the token, then Ctrl-D. Do not put it in any file in this folder.
4. `wsl -d monai-ci -u root -- bash /root/ci-runner/verify-isolation.sh` must
   print only `OK`. Then
   `wsl -d monai-ci -u root -- systemctl enable --now monai-ci-runner.service`.
5. **You, elevated:** `.\3-keepalive-task.ps1` so the VM survives reboots.
6. Add test-data hosts to `/etc/tinyproxy/allowed-domains.txt` after the first
   dispatched nightly shows denials (`journalctl -u tinyproxy`), then
   `systemctl reload tinyproxy`.
7. Merge the workflow PR only after the runner is online, otherwise queued jobs
   wait forever. Then remove the old host runner service (listed by
   `Get-Service "actions.runner.*"`) from an elevated shell, after confirming
   a Linux nightly passes. Do not remove it before that.

## Persistent fallback (no PAT)

A one-time registration token (repo Settings > Actions > Runners > New) supports
one ephemeral job only. Without a PAT, register once without `--ephemeral`,
run `run.sh` as `runner` under a unit of your own, and accept that job state is
not reset per job; add a monthly `wsl --export`/`--import` rebuild from a clean
baseline instead. This is weaker; prefer the PAT.

## Teardown

`wsl --unregister monai-ci` (as `ci-runner`) deletes the VM disk;
`Unregister-ScheduledTask monai-ci-wsl-keepalive`; remove `ci-runner` with
`Remove-LocalUser`; delete the runner in the upstream repo settings and revoke
the PAT.
