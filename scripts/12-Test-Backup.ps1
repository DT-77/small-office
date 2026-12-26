#Requires -Version 5.1

<#
.SYNOPSIS
    Deletes a folder on purpose, brings it back from both copies and checks every file.
.DESCRIPTION
    1. Makes a shared folder of its own on DC01, with about 490 files and some awkward ones: a file that
       somebody has open, a name with an accent, an empty file, a hidden one and a very long name.
    2. Makes a backup the way the nightly task does.
    3. Deletes the folder and brings it back from DC01's second disk. Every file must have the same
       fingerprint and the same people who may open it.
    4. Does that again with the copy on LX01.
    5. Tries what must not work: using a damaged copy, and reading or wiping the copies on LX01 with DC01's key.
    6. Checks that a missed, an old, a failed and a cut-off backup are noticed.
    The answers and the times are saved in results\step-4.md. No real file is touched, and the backups
    that the test makes stay, like any other.
.EXAMPLE
    .\scripts\12-Test-Backup.ps1
#>
[CmdletBinding()]
param()

. "$PSScriptRoot\lib\Office.ps1"
$office  = Get-Office
$restore = "$PSScriptRoot\11-Restore-Folder.ps1"
$fake    = 'shares-00000000-000000.tar'

function Invoke-Part ([string]$Part) {
    (Invoke-OnWindows DC01 (Join-Path $office.Repo 'tests\backup-on-dc01.ps1') $Part) -join "`n" | ConvertFrom-StringData
}
# One fingerprint of the names, sizes and times of all copies on LX01. Any change shows.
function Get-Copies { Invoke-OnLinuxAsRoot "ls -l --time-style=+%s /srv/office-backup/shares-* | sha256sum" }

$table = @()
$wrong = 0
function Add-Answer ([string]$Tried, [string]$Answer, [string]$Right) {
    $good = $Answer -eq $Right
    if ($good) { Write-Good "${Tried}: $Answer" } else { Write-Bad "${Tried}: $Answer. It should be: $Right"; $script:wrong++ }
    $script:table += "| $Tried | $Answer | $(if ($good) { 'yes' } else { '**no**' }) |"
}

# Deletes the folder, brings it back and compares everything. Returns the minutes and seconds.
function Test-Return ([string]$From, [string]$Rights) {
    Add-Answer "The folder is deleted ($From)" "gone: $((Invoke-Part Delete).Gone)" 'gone: yes'
    $clock = [Diagnostics.Stopwatch]::StartNew()
    & $restore Backup-test -From $From | Out-Null
    $time = '{0:m\:ss}' -f $clock.Elapsed
    $now  = Invoke-Part Check
    Add-Answer "Files after the restore from $From" "$($now.Missing) missing, $($now.Changed) changed, $($now.Extra) extra" '0 missing, 0 changed, 0 extra'
    if ($From -eq 'Disk') { Add-Answer 'Files that other people can open than before' $now.Rights '0' }
    else { Add-Answer 'Anyone but admins can open the folder from LX01' $now.Others 'no' }
    Add-Answer "The shared folder on the network ($From)" $now.Share 'works'
    Add-Answer "Copies of the files that were left on the way ($From)" $now.Left '0'
    $time
}

Write-Step 'Is everything on?'
foreach ($name in 'LX01', 'DC01') {
    if (-not (Test-MachineRunning $name)) { throw "$name is off. Run .\scripts\Start-Office.ps1 first." }
    Wait-Until "$name is ready" 5 { if ($name -eq 'LX01') { Test-LinuxReady } else { Test-WindowsReady $name } }
}
Invoke-Part CleanUp | Out-Null      # an earlier test that was cut off can leave its folder behind

Assert-BackupIsCurrent

$made  = @{ Files = 0; MB = 0 }
$times = [ordered]@{}
try {
    Set-StayAwake $true
    Write-Step 'A folder to lose'
    $made = Invoke-Part Make
    Write-Good "$($made.Files) files, $($made.MB) MB"
    Add-Answer 'Another program has one of the files open' $made.Open 'yes'

    Start-OfficeBackup
    $times['The backup itself'] = "$($state.DiskMinutes) minutes for the disk, $($state.LX01Minutes) for LX01"
    Add-Answer 'Both copies are made' "Disk $($state.Disk), LX01 $($state.LX01)" 'Disk good, LX01 good'

    Write-Step 'Deleted, and back from the disk'
    $times['Folder back from DC01''s second disk'] = "$(Test-Return Disk) minutes"
    Write-Step 'Deleted, and back from LX01'
    $times['Folder back from LX01'] = "$(Test-Return LX01) minutes"

    Write-Step 'What must not work'
    Invoke-OnLinuxAsRoot "cd /srv/office-backup; new=`$(ls shares-*.tar | sort | tail -1); cp `$new $fake; sed s/`$new/$fake/ `$new.sha256 > $fake.sha256; printf X | dd of=$fake bs=1 seek=5000 conv=notrunc status=none" | Out-Null
    $answer = try { & $restore Backup-test -From LX01 -Version $fake | Out-Null; 'used' } catch { if ("$_" -match 'damaged') { 'refused' } else { "$_" } }
    Add-Answer 'A copy with one wrong byte' $answer 'refused'
    Invoke-OnLinuxAsRoot "rm -f /srv/office-backup/$fake*" | Out-Null
    $before = Get-Copies
    $thief  = Invoke-Part Thief
    Add-Answer 'DC01''s key reads a copy on LX01' $thief.Read 'refused'
    Add-Answer 'DC01''s key wipes the copies on LX01' "$($thief.Wipe), copies $(if ((Get-Copies) -eq $before) { 'untouched' } else { 'changed' })" 'refused, copies untouched'

    Write-Step 'Is trouble noticed?'
    $states = Invoke-Part States
    Add-Answer 'Nothing wrong' $states.Good 'good'
    Add-Answer 'There was never a backup' $states.Never 'never made'
    Add-Answer 'The last good one is 50 hours old' $states.Old 'too old'
    Add-Answer 'The last one failed' $states.Failed 'failed'
    Add-Answer 'Only the copy for LX01 failed' $states.NoLX01 'failed'
    Add-Answer 'DC01 was switched off in the middle of one' $states.Cut 'failed'
    $answer = try { & $restore Backup-test | Out-Null; 'it says that it worked' } catch { if ("$_" -match 'Nothing came back') { 'it says so' } else { "$_" } }
    Add-Answer 'A restore that has nothing to bring back' $answer 'it says so'
}
catch {
    $reason = $_.Exception.Message -replace '\s+', ' '
    Write-Bad "The test stopped here: $reason"
    $wrong++
    $table += "| The rest | The test stopped: $reason | **no** |"
}
finally {
    Write-Step 'Cleaning up'
    # Each on its own, so that one problem doesn't keep the other from being cleaned up.
    $linux = try { Invoke-OnLinuxAsRoot "rm -f /srv/office-backup/$fake*" | Out-Null; 'yes' } catch { 'no' }
    $clean = try { (Invoke-Part CleanUp).Clean } catch { 'no' }
    Add-Answer 'The test folder and the damaged copy are gone again' "DC01 $clean, LX01 $linux" 'DC01 yes, LX01 yes'
    Set-StayAwake $false
}

$verdict = if ($wrong) { "Wrong or missing: $wrong of the $($table.Count) answers." } else { "All $($table.Count) answers are right." }
@(
    '# Step 4 test'
    ''
    "Run on $(Get-Date -Format 'd MMMM yyyy, HH:mm') with ``scripts\12-Test-Backup.ps1``. **$verdict**"
    ''
    "A shared folder with $($made.Files) files ($($made.MB) MB) is deleted twice and brought back, once from each copy."
    ''
    '| How long it took | |'
    '|---|---|'
    $times.Keys | ForEach-Object { "| $_ | $($times[$_]) |" }
    ''
    '| What was tried | What happened | Right? |'
    '|---|---|---|'
    $table
    ''
    'The six answers from "Nothing wrong" to "DC01 was switched off in the middle of one" use a made-up log. The rest really happened.'
) | Set-Content -Encoding ascii (Join-Path $office.Repo 'results\step-4.md')
$times.Keys | ForEach-Object { Write-Note "${_}: $($times[$_])" }
Write-Host "`n$verdict" -ForegroundColor $(if ($wrong) { 'Red' } else { 'Green' })
if ($wrong) { exit 1 }
