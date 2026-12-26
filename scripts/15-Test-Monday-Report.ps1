#Requires -Version 5.1

<#
.SYNOPSIS
    Makes trouble on purpose, and checks that the Monday report sees all of it.
.DESCRIPTION
    Real trouble: LX01 gets one old package back, PC01's disk is filled to 5% free, DC01's backup disk drops out
    before a backup runs, and an account appears that nobody uses.
    Then a few answers that are made up, for what can't be arranged in a few minutes: a machine that says nothing,
    a late update, a question that went wrong, and 60 days without a log-on.
    Everything is put back at the end, and a new backup is made.
    The answers are saved in results\step-5.md. No page is left in results\monday.
.EXAMPLE
    .\scripts\15-Test-Monday-Report.ps1
#>
[CmdletBinding()]
param()

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
. (Join-Path $office.Repo 'monday\Judge.ps1')
$rules  = Import-PowerShellDataFile (Join-Path $office.Repo 'monday\monday.psd1')
$tests  = Join-Path $office.Repo 'tests'

$table = @()
$wrong = 0
$how = 'real'
function Add-Answer ([string]$Tried, [string]$Answer, [string]$Right) {
    $good = $Answer -eq $Right
    if ($good) { Write-Good "${Tried}: $Answer" } else { Write-Bad "${Tried}: $Answer. It should be: $Right"; $script:wrong++ }
    $script:table += "| $Tried | $how | $Answer | $(if ($good) { 'yes' } else { '**no**' }) |"
}
# The worst level that the report gives for one topic on one machine.
function Get-Level ([object[]]$Items, [string]$Machine, [string]$Topic, [string]$Like = '*') {
    $mine = @($Items | Where-Object { $_.Machine -eq $Machine -and $_.Topic -eq $Topic -and $_.Found -like $Like })
    foreach ($level in 'now', 'soon', 'fine') { if ($mine | Where-Object Level -eq $level) { return $level } }
    'nothing'
}
function Copy-Answers ($Answers) { $new = @{}; foreach ($key in $Answers.Keys) { $new[$key] = $Answers[$key] | ConvertTo-Json -Depth 6 | ConvertFrom-Json }; $new }

Write-Step 'Is everything on?'
foreach ($name in 'LX01', 'DC01', 'PC01') {
    if (-not (Test-MachineRunning $name)) { throw "$name is off. Run .\scripts\Start-Office.ps1 first." }
    Wait-Until "$name is ready" 5 { if ($name -eq 'LX01') { Test-LinuxReady } else { Test-WindowsReady $name } }
}

Assert-BackupIsCurrent
$old = $null
Invoke-OnWindows DC01 "$tests\trouble-on-dc01.ps1" CleanUp | Out-Null      # left over from a test that was cut off
Invoke-OnWindows PC01 "$tests\full-disk-on-pc01.ps1" CleanUp | Out-Null

try {
    Set-StayAwake $true
    Write-Step 'Before'
    $before = Get-OfficeState
    $items  = @(Get-Judgement $before $rules)
    Add-Answer 'All three machines answer, and every question is answered' "$(@($items | Where-Object Topic -in 'Everything', 'Report').Count) problems" '0 problems'
    Add-Answer 'PC01''s disk before' (Get-Level $items PC01 Disk) 'fine'
    Add-Answer 'The backup before' (Get-Level $items DC01 Backup) 'fine'
    $updatesBefore = @($before.LX01.Updates).Count

    Write-Step 'Making trouble'
    # LX01: one small program goes back to an older version. The newest version of each of these three is a security update.
    $old = "$(@(Invoke-OnLinuxAsRoot @'
for name in wget nano patch; do
    now=$(dpkg-query -W -f '${Version}' $name 2>/dev/null) || continue
    old=$(apt-cache madison $name | awk '{ print $3 }' | grep -vxF "$now" | tail -1)
    [ -n "$old" ] || continue
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --allow-downgrades $name=$old > /dev/null 2>&1 < /dev/null
    echo "OLD=$name"
    break
done
'@) -match '^OLD=' -replace '^OLD=')"
    if (-not $old) { throw 'LX01 has no package that can go back to an older version.' }
    Write-Good "LX01 has an old version of $old again"
    Write-Good "PC01's disk has $((Invoke-OnWindows PC01 "$tests\full-disk-on-pc01.ps1" Make) -replace '^FREE=')% free"
    Invoke-OnWindows DC01 "$tests\trouble-on-dc01.ps1" Make | Out-Null
    Write-Good 'DC01 lost its backup disk, and has an account that nobody uses'
    $copyBefore = (Get-BackupState).LX01LastGood
    try { Start-OfficeBackup } catch { if ("$_" -ne 'The backup is not complete.') { throw }; Write-Good "As planned: $_" }
    $newCopy = (Get-BackupState).LX01LastGood -ne $copyBefore      # a good copy from last night must not pass for a new one

    Write-Step 'What does the report say?'
    $during = Get-OfficeState
    $items  = @(Get-Judgement $during $rules)
    Add-Answer 'One old package on LX01, without a security update' "$(@($during.LX01.Updates).Count - $updatesBefore) more missing, $(Get-Level $items LX01 Updates '[1-9]*missing*')" '1 more missing, now'
    Add-Answer 'PC01''s disk is nearly full' (Get-Level $items PC01 Disk 'C:*') 'now'
    Add-Answer 'The copy on the lost disk' (Get-Level $items DC01 Backup "*second disk: failed*") 'now'
    Add-Answer 'The copy on LX01 is made all the same' "$(Get-Level $items DC01 Backup '*for LX01 is good*'), $(if ($newCopy) { 'and new' } else { 'but old' })" 'fine, and new'
    Add-Answer 'A new account that nobody has used yet' (Get-Level $items DC01 Accounts) 'fine'
    $how    = 'real, pretending that it is 60 days later'
    $later  = @(Get-Judgement $during $rules (Get-Date).AddDays(60))
    $line   = "$(($later | Where-Object Topic -eq 'Accounts').Found)"
    Add-Answer 'The same account 60 days later' $(if ($line -like '*Report Test (never used)*') { 'in the report' } else { 'missing' }) 'in the report'
    Add-Answer 'A locked account 60 days later' $(if ($line -like '*Report Locked*') { 'in the report' } else { 'left out' }) 'left out'

    Write-Step 'Made-up answers'
    $how  = 'made up'
    $fake = Copy-Answers $before; $fake.PC01 = $null
    Add-Answer 'A machine that says nothing' (Get-Level (Get-Judgement $fake $rules) PC01 Everything) 'now'
    $fake = Copy-Answers $before; $fake.PC01.Updates = @([pscustomobject]@{ Title = 'x'; Security = $true; Optional = $false; Since = (Get-Date).AddDays(-20).ToString('yyyy-MM-dd') })
    Add-Answer 'A security update from 20 days ago' (Get-Level (Get-Judgement $fake $rules) PC01 Updates '*more than*') 'now'
    $fake.PC01.Updates[0].Optional = $true
    Add-Answer 'A driver that nobody has to install' (Get-Level (Get-Judgement $fake $rules) PC01 Updates) 'fine'
    $fake = Copy-Answers $before; $fake.PC01.Updates = @(); $fake.PC01.Problems = @('updates: no internet')
    $made = @(Get-Judgement $fake $rules)
    Add-Answer 'Windows Update gives no answer' "$(Get-Level $made PC01 Report), updates: $(Get-Level $made PC01 Updates)" 'now, updates: nothing'
    $fake = Copy-Answers $before; $fake.LX01.Copies.Hours = 50
    Add-Answer 'LX01 got its last copy 50 hours ago' (Get-Level (Get-Judgement $fake $rules) LX01 Backup) 'now'
    $fake.LX01.Copies.Hours = -1
    Add-Answer 'LX01 has no copy at all' (Get-Level (Get-Judgement $fake $rules) LX01 Backup) 'now'
    $fake = Copy-Answers $before; $fake.PC01.Restart = $true
    Add-Answer 'Updates that wait for a restart' (Get-Level (Get-Judgement $fake $rules) PC01 Updates '*restart*') 'now'
    $fake = Copy-Answers $before; $fake.PC01.Trial = 12
    Add-Answer 'A trial that ends in 12 days' (Get-Level (Get-Judgement $fake $rules) PC01 'Windows trial') 'soon'
    $page = ConvertTo-Page @([pscustomobject]@{ Level = 'now'; Machine = 'PC01'; Topic = 'x'; Found = '<script>alert(1)</script>'; Do = '' }) $office.Company
    Add-Answer 'A name with code in it runs on the page' $(if ($page -match '<script>') { 'yes' } else { 'no' }) 'no'
}
catch {
    $reason = $_.Exception.Message -replace '\s+', ' '
    Write-Bad "The test stopped here: $reason"
    $wrong++
    $table += "| The rest | | The test stopped: $reason | **no** |"
}
finally {
    Write-Step 'Putting everything back'
    $how = 'real'
    # Each on its own, so that one problem doesn't keep the others from being put back.
    $clean = try { (Invoke-OnWindows DC01 "$tests\trouble-on-dc01.ps1" CleanUp) -replace '^CLEAN=' } catch { 'no' }
    $free  = try { [int]((Invoke-OnWindows PC01 "$tests\full-disk-on-pc01.ps1" CleanUp) -replace '^FREE=') } catch { 0 }
    $linux = try { if ($old) { Invoke-OnLinuxAsRoot "DEBIAN_FRONTEND=noninteractive apt-get install -y -qq $old > /dev/null 2>&1 < /dev/null" }; 'yes' } catch { 'no' }
    try { Start-OfficeBackup; $again = 'good' } catch { $again = 'failed' }
    Add-Answer 'Everything is back, and a new backup is made' "DC01 $clean, LX01 $linux, PC01 $(if ($free -gt $rules.DiskSoonPercent) { 'yes' } else { 'no' }), backup $again" 'DC01 yes, LX01 yes, PC01 yes, backup good'
    Set-StayAwake $false
}

$verdict = if ($wrong) { "Wrong or missing: $wrong of the $($table.Count) answers." } else { "All $($table.Count) answers are right." }
@(
    '# Step 5 test'
    ''
    "Run on $(Get-Date -Format 'd MMMM yyyy, HH:mm') with ``scripts\15-Test-Monday-Report.ps1``. **$verdict**"
    ''
    '"now" means today, "soon" means this week, and "fine" means that there is nothing to do.'
    ''
    '"real" was asked from the machines. "made up" is an answer that the report was given, to see what it makes of it.'
    ''
    '| What was tried | How | What the report said | Right? |'
    '|---|---|---|---|'
    $table
) | Set-Content -Encoding ascii (Join-Path $office.Repo 'results\step-5.md')
Write-Host "`n$verdict" -ForegroundColor $(if ($wrong) { 'Red' } else { 'Green' })
if ($wrong) { exit 1 }
