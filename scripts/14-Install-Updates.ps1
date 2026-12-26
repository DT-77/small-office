#Requires -Version 5.1

<#
.SYNOPSIS
    Installs the missing updates, one machine at a time.
.DESCRIPTION
    1. Checks that both copies of the last backup are good. If not, it doesn't start.
    2. LX01, then PC01, then DC01: fetches and installs the updates, and restarts the machine if it asks
       for that. The next machine only gets its turn when this one is back. Some updates only show up after
       others, so Windows is asked again, up to four times.
    It leaves out drivers, previews and anything with new licence terms.
    Afterwards run the Monday report again, and the tests.
    If an update breaks something, a saved point is the quickest way back. Make one first:
    .\scripts\Stop-Office.ps1 -SaveAs 'Before updates', and then .\scripts\Start-Office.ps1
.PARAMETER Only
    One machine instead of all three.
.EXAMPLE
    .\scripts\14-Install-Updates.ps1
#>
[CmdletBinding()]
param([ValidateSet('LX01', 'PC01', 'DC01')][string]$Only)

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
$names  = if ($Only) { @($Only) } else { 'LX01', 'PC01', 'DC01' }

Write-Step 'Before we start'
foreach ($name in 'LX01', 'DC01', 'PC01') {
    if (-not (Test-MachineRunning $name)) { throw "$name is off. Run .\scripts\Start-Office.ps1 first." }
}
Wait-Until 'DC01 is ready' 5 { Test-WindowsReady DC01 }
Wait-OfficeBackup
$state = Get-BackupState
foreach ($copy in 'Disk', 'LX01') {
    if ($state.$copy -ne 'good') { throw "The backup is not in order ($copy is $($state.$copy)). Run .\scripts\10-Set-Backup.ps1 first." }
}
Write-Good "Both copies of the backup are good. The last one is from $($state.DiskLastGood)"

$left = 0
try {
    Set-StayAwake $true
    foreach ($name in $names) {
        Write-Step "Updating $name"
        $clock = [Diagnostics.Stopwatch]::StartNew()
        if ($name -eq 'LX01') {
            Wait-Until 'LX01 is ready' 5 { Test-LinuxReady }
            $before = Invoke-OnLinux 'cat /proc/sys/kernel/random/boot_id'
            $said = Invoke-OnLinuxAsRoot @'
export DEBIAN_FRONTEND=noninteractive
# Ubuntu also updates itself in the night. If it is busy with that, wait for it.
apt-get -o DPkg::Lock::Timeout=600 -qq --error-on=any update
number=$(apt-get -s dist-upgrade | grep -c '^Inst ' || true)
# If we changed a settings file ourselves, keep ours.
apt-get -o DPkg::Lock::Timeout=600 -y -qq -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold dist-upgrade > /var/log/office-updates.log 2>&1 < /dev/null
echo "NUMBER=$number"
echo "RESTART=$(if [ -e /var/run/reboot-required ]; then echo yes; else echo no; fi)"
'@
            $answer = ($said -match '^(NUMBER|RESTART)=') -join "`n" | ConvertFrom-StringData
            Write-Good "$($answer.NUMBER) updates installed"
            if ($answer.RESTART -eq 'yes') {
                Restart-Machine LX01
                Wait-Until 'LX01 has restarted' 5 { (Test-LinuxReady) -and (Invoke-OnLinux 'cat /proc/sys/kernel/random/boot_id') -ne $before }
            }
        }
        else {
            $done = $false
            foreach ($round in 1..4) {
                Wait-Until "$name is ready" 15 { Test-WindowsReady $name }
                if ($round -eq 1) { Write-Note 'Nothing moves on the screen while Windows installs. The big update of a month took twelve minutes.' }
                $said = Invoke-OnWindows $name (Join-Path $office.Repo 'monday\Install-WindowsUpdates.ps1')
                Show-Answers ($said -match '^  (OK|NO)  ')
                $answer = ($said -match '^(LEFT|DONE|RESTART)=') -join "`n" | ConvertFrom-StringData
                if ($answer.RESTART -eq 'yes') {
                    Restart-Machine $name
                    # Windows sometimes restarts a second time by itself to finish an update. So being back is not enough:
                    # it has to stay on for two minutes. A question that is asked in between would never get an answer.
                    $script:since = $null
                    Wait-Until "$name has restarted, and stays on" 45 {
                        if (-not (Test-WindowsReady $name)) { $script:since = $null }
                        elseif (-not $since) { $script:since = Get-Date }
                        $since -and ((Get-Date) - $since).TotalSeconds -gt 120
                    }
                    continue
                }
                if ($answer.DONE -eq 'yes') { $done = $true; break }
            }
            $left += [int]$answer.LEFT
            # An update can say that it worked and still undo itself at the restart. Only an empty list counts.
            if (-not $done) { Write-Bad "$name still has updates to install after four rounds"; $left++ }
        }
        Write-Note ('{0} took {1:mm\:ss} minutes' -f $name, $clock.Elapsed)
    }
}
finally { Set-StayAwake $false }

if ($left) { throw "$left updates could not be installed. See above." }
Write-Step 'Next: .\scripts\13-Monday-Report.ps1, and the tests'
