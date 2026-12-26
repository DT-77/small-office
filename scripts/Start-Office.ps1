#Requires -Version 5.1

<#
.SYNOPSIS
    Switches the office on: LX01 first, because the other two get out through it.
.DESCRIPTION
    The machines run in the background. To see a screen, go to C:\SmallOffice\machines
    and double-click the machine's file, for example LX01.vmx. VMware then opens it.
    It waits until all three are ready, which takes about a minute.
.EXAMPLE
    .\scripts\Start-Office.ps1
#>
[CmdletBinding()]
param()

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office

Write-Step 'Starting the office'
foreach ($name in 'LX01', 'DC01', 'PC01') {
    if (-not (Test-Path (Get-MachineFile $name))) { Write-Note "$name is not built yet" }
    elseif (Test-MachineRunning $name) { Write-Good "$name was already on" }
    else {
        Invoke-VMrun start $name nogui | Out-Null
        Write-Good "$name is on"
    }
}
foreach ($name in 'LX01', 'DC01', 'PC01' | Where-Object { Test-Path (Get-MachineFile $_) }) {
    try { Wait-Until "$name is ready" 5 { if ($name -eq 'LX01') { Test-LinuxReady } else { Test-WindowsReady $name } } }
    catch { Write-Bad "$name is on, but it gave no answer for five minutes. Look at its screen." }
}
