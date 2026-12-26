#Requires -Version 5.1

<#
.SYNOPSIS
    Makes the staff accounts match the staff list. New starters, job changes and leavers.
.DESCRIPTION
    1. Sends staff\staff.csv and staff\Update-Staff.ps1 to DC01 and runs the script there.
    2. Shows what it did, or with -Practice what it would do.
    3. Fetches the first passwords of new accounts and stores them encrypted on the laptop.
       Show-Password.ps1 shows one of them.
    4. Copies the log to results\staff-log.csv.
    docs\staff-guide.md explains the list and the rules on one page.
.PARAMETER Practice
    Show what would happen and change nothing. Always do this first.
.PARAMETER List
    Another list than staff\staff.csv.
.EXAMPLE
    .\scripts\6-Update-Staff.ps1 -Practice
.EXAMPLE
    .\scripts\6-Update-Staff.ps1
#>
[CmdletBinding()]
param([switch]$Practice, [string]$List)

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
if (-not $List) { $List = Join-Path $office.Repo 'staff\staff.csv' }
if (-not (Test-Path $List)) { throw "There is no list called $List." }

Write-Step $(if ($Practice) { 'Practice mode: this is what would happen' } else { 'Updating the accounts' })
try { Show-Answers (Invoke-StaffScript $List -Practice:$Practice) }
catch {
    Show-Answers ($_.Exception.Message -split "`n")
    exit 1
}
if (-not $Practice) {
    $log = Join-Path $office.Repo 'results\staff-log.csv'
    New-Item -ItemType Directory -Force (Split-Path $log) | Out-Null
    try { Copy-FromWindows DC01 'C:\Office\staff-log.csv' $log }
    catch { Write-Bad 'The accounts are done, but the log could not be copied. Close results\staff-log.csv and run this again.' }
}
