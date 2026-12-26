#Requires -Version 5.1

<#
.SYNOPSIS
    Brings a department folder back from the backup, and says how long it took.
.DESCRIPTION
    Files that are still in the folder stay as they are, unless you add -Replace. Nothing is ever deleted.
    The copy on DC01's second disk also knows who may open what. The copy on LX01 doesn't, so this script
    gives a department folder its rights again first. Any other folder then only opens for admins.
.PARAMETER Folder
    The name of the folder, such as Design.
.PARAMETER From
    Disk is DC01's second disk, and the normal choice. LX01 is for when DC01's own copy is gone or can't be trusted.
.PARAMETER Version
    Which backup to take. Without it, the newest one. -List shows them all.
.PARAMETER List
    Only show which backups there are.
.PARAMETER Replace
    Also put the old version back over files that are still there, for example after ransomware.
.EXAMPLE
    .\scripts\11-Restore-Folder.ps1 Design
.EXAMPLE
    .\scripts\11-Restore-Folder.ps1 Design -From LX01 -List
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[\w-]+$')][string]$Folder,
    [ValidateSet('Disk', 'LX01')][string]$From = 'Disk',
    [ValidatePattern('^[\w/:.-]*$')][string]$Version,
    [switch]$List,
    [switch]$Replace
)

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
$script = Join-Path $office.Repo 'backup\Restore-Folder.ps1'
$inside = 'C:\Office\Backup'
$parcel = Join-Path $office.PrivatePath 'parcel-back.tar'
$team   = $office.Departments | Where-Object { $_ -eq $Folder }      # empty if it is not a department folder
if ($team) { $Folder = $team }                                      # design becomes Design. LX01 sees a difference
foreach ($name in @('DC01') + $(if ($From -eq 'LX01') { 'LX01' })) {
    if (-not (Test-MachineRunning $name)) { throw "$name is off. Run .\scripts\Start-Office.ps1 first." }
    Wait-Until "$name is ready" 5 { if ($name -eq 'LX01') { Test-LinuxReady } else { Test-WindowsReady $name } }
}

if ($List) {
    Write-Step "Backups on $From"
    if ($From -eq 'Disk') { Show-Answers (Invoke-OnWindows DC01 $script $Folder, '-List' -Folder $inside) }
    else { Show-Answers (Invoke-OnLinuxAsRoot "cd /srv/office-backup; for f in shares-*.tar; do echo `"  `$f   made `$(date -r `$f '+%-d %B %Y, %H:%M')`"; done") }
    return
}

Write-Step "Bringing $Folder back from $From"
if ($Replace) {
    Write-Note "Files that are in $Folder now go back to the version of that day. Later changes in them are lost."
    if ((Read-Host '      Type yes to go on') -ne 'yes') { throw 'Stopped. Nothing was changed.' }
}
if ($From -eq 'Disk') { Wait-OfficeBackup }
$clock = [Diagnostics.Stopwatch]::StartNew()
$more  = @(if ($Replace) { '-Replace' })
if ($From -eq 'Disk') {
    if ($Version) { $more += '-Version', $Version }
    Show-Answers (Invoke-OnWindows DC01 $script (@($Folder) + $more) -Folder $inside)
    # If DC01 started while the folder was gone, Windows has stopped sharing it. This shares it again.
    if ($team) { Invoke-OnWindows DC01 (Join-Path $office.Repo 'setup\domain\fill-domain.ps1') | Out-Null }
}
else {
    try {
        # LX01 compares the copy with the fingerprint from the day it came in. A damaged copy is never used.
        $said = @(Invoke-OnLinuxAsRoot @"
cd /srv/office-backup
copy='$Version'
[ -n "`$copy" ] || copy=`$(ls shares-*.tar | sort | tail -1)
[ -f "`$copy" ] || { echo "PROBLEM There is no copy called `$copy."; exit 0; }
sha256sum --status -c "`$copy.sha256" || { echo "PROBLEM `$copy is damaged. Take an older one (-List)."; exit 0; }
install -m 600 -o $($office.Admin) "`$copy" /tmp/parcel-back.tar
echo "  OK  `$copy is still exactly what DC01 sent"
"@)
        if ($said -match '^PROBLEM') { throw "$($said -match '^PROBLEM' -replace '^PROBLEM ')" }
        Show-Answers $said
        Copy-FromLinux '/tmp/parcel-back.tar' $parcel
        Copy-ToWindows DC01 $parcel "$inside\parcel-back.tar"
        if ($team) { Invoke-OnWindows DC01 (Join-Path $office.Repo 'setup\domain\fill-domain.ps1') | Out-Null }
        Show-Answers (Invoke-OnWindows DC01 $script (@($Folder, '-FromParcel') + $more) -Folder $inside)
        Write-Note 'LX01 does not know who may open what. If a folder inside it was only for a few people, close that one again.'
    }
    finally {
        # The parcel holds the files of every department, so it doesn't stay anywhere on the way.
        Remove-Item $parcel -ErrorAction SilentlyContinue
        try { Invoke-VMrun deleteFileInGuest DC01 "$inside\parcel-back.tar" -Inside | Out-Null } catch { }      # normally it is gone already
        Invoke-OnLinux 'rm -f /tmp/parcel-back.tar'
    }
}
Write-Good ('{0} is back, after {1:m\:ss} minutes' -f $Folder, $clock.Elapsed)
