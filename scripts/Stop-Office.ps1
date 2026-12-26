#Requires -Version 5.1

<#
.SYNOPSIS
    Shuts the office down properly, and can save a point to go back to.
.DESCRIPTION
    With -SaveAs, VMware takes a snapshot of each machine once all three are off. Saving them
    together matters: the server and the staff computer must agree about each other.
    To go back, use Restore-Office.ps1. It takes all three back together.
.PARAMETER SaveAs
    A name for the snapshot. Leave it out to only shut down.
.EXAMPLE
    .\scripts\Stop-Office.ps1
.EXAMPLE
    .\scripts\Stop-Office.ps1 -SaveAs 'Step 1 works'
#>
[CmdletBinding()]
param([string]$SaveAs)

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
$built  = 'PC01', 'DC01', 'LX01' | Where-Object { Test-Path (Get-MachineFile $_) }

$open   = $built | Where-Object { $SaveAs -and (Test-WindowOpen $_) }
if ($open) { throw "$($open -join ' and ') is open in a VMware window, so it can't be saved. Close the window first and choose Run in Background." }
if ($SaveAs) {
    if (Test-Path (Join-Path $office.PrivatePath 'fault.txt')) { throw 'Something is still broken on purpose, and that would be saved too. Run .\scripts\16-Break-Something.ps1 -Repair first.' }
    foreach ($name in $built) {
        $points = @((Invoke-VMrun listSnapshots $name) -split '\r?\n' | Select-Object -Skip 1)
        if ($SaveAs -in $points) { throw "$name already has a saved point called '$SaveAs'. Choose another name." }
    }
}

Write-Step 'Shutting the office down'
if ('DC01' -in $built -and (Test-MachineRunning DC01) -and (Test-WindowsReady DC01)) {
    try { Wait-OfficeBackup } catch { Write-Note 'DC01 did not say if it is making a backup.' }
}
foreach ($name in $built) {
    if (Test-MachineRunning $name) { Invoke-VMrun stop $name soft | Out-Null }
    Write-Good "$name is off"
}

if ($SaveAs) {
    Write-Step "Saving '$SaveAs'"
    foreach ($name in $built) {
        Invoke-VMrun snapshot $name $SaveAs | Out-Null
        Write-Good $name
    }
}
