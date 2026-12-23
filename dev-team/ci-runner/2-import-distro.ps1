<#
Step 2 of 3. Run AS THE CI USER (not as yourself):
  runas /user:ci-runner /profile "powershell -NoProfile -ExecutionPolicy Bypass -File C:\ProgramData\monai-ci\2-import-distro.ps1"
Downloads the Ubuntu 24.04 WSL rootfs, imports it as the dedicated `monai-ci`
distro in this user's own profile, installs the isolation wsl.conf, and
restarts the distro. This distro is registered only for this user: your own
WSL distros are invisible to it and vice versa.
#>
param(
    [string]$ShareDir = 'C:\ProgramData\monai-ci',
    [string]$DistroName = 'monai-ci'
)
$ErrorActionPreference = 'Stop'
if ($env:USERNAME -ne 'ci-runner') { throw "Run as ci-runner, not $env:USERNAME." }

Copy-Item (Join-Path $ShareDir 'ci-wslconfig.txt') "$env:USERPROFILE\.wslconfig" -Force

$root = "$env:USERPROFILE\wsl"
New-Item -ItemType Directory -Force $root | Out-Null
$tar = Join-Path $root 'ubuntu-noble-wsl-amd64.rootfs.tar.gz'
if (-not (Test-Path $tar)) {
    Invoke-WebRequest -UseBasicParsing `
        -Uri 'https://cloud-images.ubuntu.com/wsl/releases/24.04/current/ubuntu-noble-wsl-amd64-wsl.rootfs.tar.gz' `
        -OutFile $tar
}
if (-not ((wsl -l -q) -replace "`0", '' | Select-String -SimpleMatch $DistroName)) {
    wsl --import $DistroName "$root\$DistroName" $tar --version 2
}

# wsl.conf and the setup files go in as root BEFORE the first start with isolation on.
# Piping through `wsl -u root` writes inside the distro's own disk.
Get-Content -Raw (Join-Path $ShareDir 'wsl.conf') | wsl -d $DistroName -u root -- tee /etc/wsl.conf | Out-Null
wsl --terminate $DistroName

# Copy the setup files in (no drive mounts exist inside, so stream them).
$files = 'monai-ci-bootstrap.sh','monai-ci-firewall.sh','monai-ci-runner-loop.sh','monai-ci-firewall.service',
         'monai-ci-runner.service','tinyproxy.conf','allowed-domains.txt','verify-isolation.sh'
wsl -d $DistroName -u root -- mkdir -p /root/ci-runner
foreach ($f in $files) {
    (Get-Content -Raw (Join-Path $ShareDir $f)) -replace "`r`n", "`n" |
        wsl -d $DistroName -u root -- tee "/root/ci-runner/$f" | Out-Null
}
Write-Host "Imported. Verify automount is off:"
wsl -d $DistroName -u root -- bash -c 'ls /mnt; echo "(empty above = good)"'
Write-Host "`nNext, still as ci-runner:  wsl -d $DistroName -u root -- bash /root/ci-runner/monai-ci-bootstrap.sh"
