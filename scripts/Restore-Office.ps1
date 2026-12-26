#Requires -Version 5.1

<#
.SYNOPSIS
    Takes all three machines back to a saved point. Everything after that point is lost.
.DESCRIPTION
    The three always go back together. PC01 and DC01 share a secret, and it changes now and then.
    If only one of them went back, they would no longer recognise each other.
    Afterwards all three are off. Start-Office.ps1 switches them on again.
.PARAMETER To
    The name of the saved point, as it was given to Stop-Office.ps1 -SaveAs.
.EXAMPLE
    .\scripts\Restore-Office.ps1 'Step 1 works'
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$To)

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
$names  = 'LX01', 'DC01', 'PC01'

# Look first. If one of the three can't go back, none of them does.
foreach ($name in $names) {
    if (Test-WindowOpen $name) { throw "$name is open in a VMware window, so it can't go back. Close the window first and choose Run in Background." }
    $points = @((Invoke-VMrun listSnapshots $name) -split '\r?\n' | Select-Object -Skip 1)
    if ($To -notin $points) { throw "$name has no saved point called '$To'. It has: $($points -join ', ')." }
}

Write-Step "Going back to '$To'"
Write-Note 'Everything that happened on LX01, DC01 and PC01 after that will be gone.'
if ((Read-Host '      Type yes to go on') -ne 'yes') { throw 'Stopped. Nothing was changed.' }
foreach ($name in $names) {
    if (Test-MachineRunning $name) { Invoke-VMrun stop $name hard | Out-Null }
    Invoke-VMrun revertToSnapshot $name $To | Out-Null
    Write-Good $name
}
# Stop-Office.ps1 never saves a point with a fault in it. So a fault made by script 16 is gone now, and its note can go too.
Remove-Item (Join-Path $office.PrivatePath 'fault.txt') -ErrorAction SilentlyContinue
