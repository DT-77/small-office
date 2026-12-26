#Requires -Version 5.1

<#
.SYNOPSIS
    Sets the house rules for every account and every staff PC, from one file.
.DESCRIPTION
    1. Sends rules\house-rules.psd1 and rules\Set-HouseRules.ps1 to DC01 and runs the script there.
       It writes the rules into Group Policy.
    2. Shows what it did, or with -Practice what it would do.
    3. Copies the log to results\rules-log.csv.
    4. Lets DC01 and PC01 fetch the rules now, and waits until they really have them. DC01 puts that off
       in the first six minutes after it starts. In a real office every PC does this by itself: at each
       start, and again within two hours. This also happens when there was nothing to change, because
       the last run may have been cut off here.
    5. Restarts PC01, because the screen lock only counts from the next start.
    docs\rules-guide.md explains the rules on one page.
.PARAMETER Practice
    Show what would happen and change nothing. Always do this first.
.EXAMPLE
    .\scripts\8-Set-House-Rules.ps1 -Practice
.EXAMPLE
    .\scripts\8-Set-House-Rules.ps1
#>
[CmdletBinding()]
param([switch]$Practice)

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
$rules  = Join-Path $office.Repo 'rules'

Write-Step 'Is everything on?'
foreach ($name in 'DC01', 'PC01') {
    if (-not (Test-MachineRunning $name)) { throw "$name is off. Run .\scripts\Start-Office.ps1 first." }
    Wait-Until "$name is ready" 5 { Test-WindowsReady $name }
}

# 1 and 2. The rules go to DC01.
Write-Step $(if ($Practice) { 'Practice mode: this is what would happen' } else { 'Setting the rules' })
Copy-ToWindows DC01 "$rules\house-rules.psd1" 'C:\Office\house-rules.psd1'
$arguments = @('C:\Office\house-rules.psd1') + $(if ($Practice) { '-Practice' })
try { $said = Invoke-OnWindows DC01 "$rules\Set-HouseRules.ps1" $arguments }
catch {
    Show-Answers ($_.Exception.Message -split "`n")
    exit 1
}
Show-Answers $said
if ($Practice) { return }
$changed = -not ($said -match '^Nothing to do')

# 3. The log.
if ($changed) {
    $log = Join-Path $office.Repo 'results\rules-log.csv'
    New-Item -ItemType Directory -Force (Split-Path $log) | Out-Null
    try { Copy-FromWindows DC01 'C:\Office\rules-log.csv' $log }
    catch { Write-Bad 'The rules are set, but the log could not be copied. Close results\rules-log.csv and copy it from DC01.' }
}

# 4. Both machines fetch the rules. DC01 needs them too, because it checks every password.
Write-Step 'Handing them out'
Write-Note 'If DC01 has just started, this takes up to six minutes.'
foreach ($name in 'DC01', 'PC01') {
    Wait-Until "$name has the rules" 10 {
        $script:said = (Invoke-OnWindows $name "$rules\Get-NewRules.ps1") -join "`n" | ConvertFrom-StringData
        $said.HasRules -eq 'yes'
    }
}

# 5. The last answer came from PC01. Don't restart it while somebody is working on it.
if ($changed -and $said.Person) { Write-Note "$($said.Person) is logged on at PC01, so it is not restarted. The screen lock counts from its next start." }
elseif ($changed) {
    Restart-Machine PC01
    Wait-Until 'PC01 restarted' 10 { Test-WindowsReady PC01 }
}
Write-Step 'Next: .\scripts\9-Test-House-Rules.ps1'
