# Runs inside DC01. Says for each of the two copies when the last good one was made, and what is wrong if something is.
# The Monday report asks this too.
param([switch]$Start, [switch]$IsRunning)
$ErrorActionPreference = 'Stop'
$task = Get-ScheduledTask 'Office backup' -ErrorAction SilentlyContinue      # not there before script 10 has run
if ($IsRunning) { if ($task -and $task.State -eq 'Running') { 'yes' } else { 'no' }; return }

$settings = Import-PowerShellDataFile "$PSScriptRoot\backup.psd1"
$log      = "$PSScriptRoot\backup-log.csv"
if ($Start) { Start-ScheduledTask 'Office backup'; return }

# A backup that was cut off leaves busy.txt behind and nothing in the log. One can also end while this is looking, so look twice.
$busy  = "$PSScriptRoot\busy.txt"
$begun = if (Test-Path $busy) { try { [datetime](Get-Content $busy -TotalCount 1) } catch { Get-Date } }
$runs  = (Get-ScheduledTask 'Office backup').State -eq 'Running'
$cut   = $begun -and -not $runs -and (Test-Path $busy)

$lines = if (Test-Path $log) { @(Import-Csv $log) } else { @() }
"Running=$(if ($runs) { 'yes' } else { 'no' })"
"Lines=$($lines.Count)"
"Script=$((Get-FileHash "$PSScriptRoot\Start-Backup.ps1").Hash)"      # the tests compare this with the project
foreach ($copy in 'Disk', 'LX01') {
    $mine  = @($lines | Where-Object Copy -eq $copy)
    $good  = $mine | Where-Object Result -eq 'good' | Select-Object -Last 1
    $last  = $mine | Select-Object -Last 1
    $hours = if ($good) { ((Get-Date) - [datetime]$good.Time).TotalHours }
    # The log only knows how it went that night. Is the disk still there today?
    $gone  = $copy -eq 'Disk' -and -not (Get-Volume | Where-Object FileSystemLabel -eq 'Office backup')
    $state = if (-not $last) { 'never made' }
        elseif ($gone) { 'failed: The backup disk is not there.' }
        elseif ($cut -and [datetime]$last.Time -lt $begun) { "failed: The last backup was cut off at $($begun.ToString('HH:mm')), perhaps because DC01 was switched off" }
        elseif ($last.Result -ne 'good') { "failed: $($last.Detail)" }
        elseif ($hours -gt $settings.TooOld) { "too old: $([int]$hours) hours" }
        else { 'good' }
    "$copy=$state"
    "${copy}LastGood=$(if ($good) { $good.Time } else { 'never' })"
    "${copy}Detail=$($last.Detail)"
    "${copy}Minutes=$($last.Minutes)"
}
