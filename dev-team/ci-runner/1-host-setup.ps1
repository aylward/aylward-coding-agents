<#
Step 1 of 3. Run in an ELEVATED PowerShell on the host, as yourself.
Creates the standard local user that owns the CI WSL2 VM, caps its WSL
resources, copies the (secret-free) setup files where that user can read them,
and checks that the user cannot read your projects or data.
Nothing is installed. Review before running.
#>
param(
    [string]$CiUser = 'ci-runner',
    [string]$Memory = '64GB',
    [int]$Processors = 16,
    [string]$Swap = '16GB',
    [string]$ShareDir = 'C:\ProgramData\monai-ci'
)
$ErrorActionPreference = 'Stop'
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run this in an elevated PowerShell.'
}

# 1. Standard (non-admin) local user. The password is prompted, never stored in a file.
if (-not (Get-LocalUser -Name $CiUser -ErrorAction SilentlyContinue)) {
    $pw = Read-Host -AsSecureString "Password for new local user $CiUser"
    New-LocalUser -Name $CiUser -Password $pw -PasswordNeverExpires -UserMayNotChangePassword `
        -Description 'Owns the isolated monai-ci WSL2 VM (GitHub Actions runner)' | Out-Null
    Add-LocalGroupMember -Group 'Users' -Member $CiUser
}
if ((Get-LocalGroupMember -Group 'Administrators' -ErrorAction SilentlyContinue).Name -match "\\$CiUser$") {
    throw "$CiUser is an administrator; remove it from Administrators."
}
# Not allowed to sign in over the network/RDP.
Write-Host "Consider: secpol.msc > Deny log on through Remote Desktop Services / Deny access from network -> $CiUser"

# 2. Secret-free setup files, readable by the CI user.
New-Item -ItemType Directory -Force $ShareDir | Out-Null
Copy-Item -Path (Join-Path $PSScriptRoot '*') -Destination $ShareDir -Recurse -Force -Exclude '1-host-setup.ps1'
icacls $ShareDir /inheritance:r /grant:r 'Administrators:(OI)(CI)F' "${CiUser}:(OI)(CI)RX" | Out-Null

# 3. The CI user's WSL VM limits (separate from your own .wslconfig).
$profileDir = "C:\Users\$CiUser"
Write-Host "Profile $profileDir is created at the user's first sign-in; step 2 does that."
@"
[wsl2]
memory=$Memory
processors=$Processors
swap=$Swap
networkingMode=nat
"@ | Set-Content -Encoding ascii (Join-Path $ShareDir 'ci-wslconfig.txt')

# 4. Isolation audit: can the CI user read your work?
foreach ($p in 'C:\src', 'D:\', $env:USERPROFILE) {
    $acl = (Get-Acl $p -ErrorAction SilentlyContinue).Access |
        Where-Object { $_.IdentityReference -match 'Users|Everyone|Authenticated' -and $_.AccessControlType -eq 'Allow' }
    if ($acl) { Write-Warning "$p grants access to a broad group: $($acl.IdentityReference -join ', ') -- $CiUser could read it. Tighten before starting the runner." }
    else { Write-Host "OK    $p not readable by broad groups" }
}
Write-Host "`nNext: step 2 as $CiUser (see README.md)."
