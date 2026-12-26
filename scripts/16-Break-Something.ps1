#Requires -Version 5.1

<#
.SYNOPSIS
    Breaks something in the office and only shows what a member of staff says about it.
.DESCRIPTION
    For practice. Find the cause and repair it inside the machines, and then run this again with -Check.
    There are five faults. Without -Fault it picks one and doesn't say which.
.PARAMETER Fault
    A number from 1 to 5.
.PARAMETER Check
    Is the complaint over, and is everything the way it should be? If not, it says no more than that.
.PARAMETER Repair
    Repairs the fault for you.
.EXAMPLE
    .\scripts\16-Break-Something.ps1
.EXAMPLE
    .\scripts\16-Break-Something.ps1 -Check
#>
[CmdletBinding()]
param([ValidateRange(1, 5)][int]$Fault, [switch]$Check, [switch]$Repair)

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
$memo   = Join-Path $office.PrivatePath 'fault.txt'      # remembers which fault is waiting
foreach ($name in 'LX01', 'DC01', 'PC01') {
    if (-not (Test-MachineRunning $name)) { throw "$name is off. Run .\scripts\Start-Office.ps1 first." }
}
Wait-Until 'Everything is ready' 5 { (Test-WindowsReady DC01) -and (Test-WindowsReady PC01) }
$busy = if (Test-Path $memo) { (Get-Content $memo).Trim() }

if ($Check -or $Repair) {
    if (-not $busy) { throw 'Nothing is broken by this script at the moment.' }
    if ($Repair) { Write-Step "Repairing fault $busy"; Invoke-Fault $busy Repair }
    if ($busy -eq '5') { Write-Note 'This one takes about a minute and a half.' }
    $now = Invoke-Fault $busy Check
    if ($now.STATE -eq 'works') { Write-Good "The complaint is over. $($now.SEEN)"; Remove-Item $memo }
    else { Write-Bad 'Not solved yet, or solved in a way that leaves something wrong behind.' }
    return
}

if ($busy) { throw 'The last fault is still there. Repair it yourself and run this with -Check, or use -Repair.' }
if (-not $Fault) { $Fault = Get-Random -Minimum 1 -Maximum 6 }
$Fault | Set-Content $memo
try { Invoke-Fault $Fault Break } catch { throw "The fault was only half made. Run this with -Repair, and then try again. $($_.Exception.Message)" }
$who = (Import-PowerShellDataFile (Join-Path $office.Repo 'faults\faults.psd1'))["$Fault"]
Write-Step "$($who.Who), says:"
Write-Host "  `"$($who.Says)`""
Write-Note 'Find the cause and repair it. Then run this again with -Check.'
