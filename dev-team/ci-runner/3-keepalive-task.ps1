<#
Step 3 of 3. Run in an ELEVATED PowerShell on the host, after bootstrap and
verify-isolation.sh pass. Registers a startup task that keeps the monai-ci
distro (and so its systemd runner service) running as ci-runner without anyone
signed in. It prompts for the ci-runner password; nothing is stored in a file.
#>
param([string]$CiUser = 'ci-runner', [string]$DistroName = 'monai-ci')
$ErrorActionPreference = 'Stop'
$pw = Read-Host -AsSecureString "Password for $CiUser"
$plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($pw))
$action  = New-ScheduledTaskAction -Execute 'wsl.exe' -Argument "-d $DistroName -u root -- sleep infinity"
$trigger = New-ScheduledTaskTrigger -AtStartup
$settings = New-ScheduledTaskSettingsSet -RestartCount 99 -RestartInterval (New-TimeSpan -Minutes 1) `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -StartWhenAvailable
Register-ScheduledTask -TaskName 'monai-ci-wsl-keepalive' -Action $action -Trigger $trigger `
    -Settings $settings -User ".\$CiUser" -Password $plain -RunLevel Limited -Force | Out-Null
$plain = $null
Start-ScheduledTask -TaskName 'monai-ci-wsl-keepalive'
Write-Host 'Registered and started monai-ci-wsl-keepalive (runs as the standard user ci-runner).'
