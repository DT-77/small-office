# Runs inside DC01. Brings one folder under C:\Shares back, from the second disk or from a parcel that came from LX01.
# Files that are still there stay as they are, unless -Replace is given. It never deletes anything.
param([string]$Folder, [string]$Version, [switch]$List, [switch]$Replace, [switch]$FromParcel)

$ErrorActionPreference = 'Stop'
$settings = Import-PowerShellDataFile "$PSScriptRoot\backup.psd1"
$target   = Join-Path $settings.Folder $Folder
$parcel   = "$PSScriptRoot\parcel-back.tar"
$unpacked = "$PSScriptRoot\unpacked"

# \\?\ in front of a path lets Windows read names longer than 260 characters.
function Get-Number { if (Test-Path $target) { @([IO.Directory]::EnumerateFiles("\\?\$target", '*', 'AllDirectories')).Count } else { 0 } }
# The unpacked files are in a longer folder than the real ones, and PowerShell can't delete names that get too long there.
function Remove-Unpacked {
    if (Test-Path $unpacked) { cmd.exe /c "rd /s /q `"\\?\$unpacked`"" }
    if (Test-Path $unpacked) { throw "A copy of the files is still in $unpacked. Delete that folder by hand." }
}
# Names, sizes and times of all files. With -Replace the number can stay the same, and this still shows a difference.
function Get-Picture { if (Test-Path $target) { @((New-Object IO.DirectoryInfo "\\?\$target").EnumerateFiles('*', 'AllDirectories') | ForEach-Object { "$($_.FullName)|$($_.Length)|$($_.LastWriteTimeUtc.Ticks)" }) -join "`n" } }
$before  = Get-Number
$picture = Get-Picture

if ($FromParcel) {
    try {
        Remove-Unpacked      # left over from a run that was cut off
        New-Item -ItemType Directory $unpacked | Out-Null
        & tar.exe -xf $parcel -C $unpacked "./$Folder"
        if ($LASTEXITCODE -ne 0) { throw "There is no whole folder called $Folder in that copy." }
        if (-not @([IO.Directory]::EnumerateFiles("\\?\$unpacked", '*', 'AllDirectories')).Count) { throw "Nothing came back: $Folder is empty in that copy. Look for another one with -List." }
        if (-not (Test-Path $target)) {
            # The copy on LX01 doesn't know who may open what. A department folder already has its rights again by
            # now. Any other folder is only for admins, until somebody decides.
            New-Item -ItemType Directory $target | Out-Null
            icacls.exe $target /inheritance:r /grant:r 'SYSTEM:(OI)(CI)F' 'Administrators:(OI)(CI)F' | Out-Null
        }
        # Leave files alone that are there, whatever their age. Or, with -Replace, put back even the ones that look the same.
        $keep = if ($Replace) { '/IS', '/IT' } else { '/XC', '/XN', '/XO' }
        & robocopy.exe "$unpacked\$Folder" $target /E /COPY:DAT /DCOPY:DAT /R:1 /W:1 /NP /NFL /NDL /NJH /NJS @keep | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "Not everything could be put back (code $LASTEXITCODE)." }
    }
    finally {
        Remove-Item $parcel -ErrorAction SilentlyContinue
        Remove-Unpacked
    }
}
else {
    $disk = Get-Volume | Where-Object FileSystemLabel -eq 'Office backup'
    if (-not $disk) { throw 'The backup disk is not there.' }
    $place = $disk.Path.TrimEnd('\')
    $sets  = @(Get-WBBackupSet -BackupTarget (New-WBBackupTarget -Volume (Get-WBVolume -AllVolumes | Where-Object VolumeLabel -eq 'Office backup')) -WarningAction SilentlyContinue | Sort-Object BackupTime)
    if ($List) { $sets | ForEach-Object { '  {0}   made {1:d MMMM yyyy, HH:mm}' -f $_.VersionId, $_.BackupTime }; return }
    if (-not $sets) { throw 'There is no backup on that disk.' }
    $set = if ($Version) { $sets | Where-Object VersionId -eq $Version } else { $sets[-1] }
    if (-not $set) { throw "There is no version $Version. Use -List to see them all." }
    $how  = if ($Replace) { 'Overwrite' } else { 'Skip' }
    $said = & wbadmin.exe start recovery "-version:$($set.VersionId)" "-backupTarget:$place" -itemType:File "-items:$target" -recursive "-overwrite:$how" -quiet | Out-String
    if ($LASTEXITCODE -ne 0) {
        if ($said -match 'in progress') { throw 'DC01 is busy with its backup. Try again when that is done, in about three minutes.' }
        throw "Windows Server Backup could not bring $Folder back from version $($set.VersionId). If the folder was already gone that night, take an older version (-List). It said: $((($said -split 'Preparing to recover files\.\.\.')[-1] -replace '\s+', ' ').Trim())"
    }
    "  OK  From version $($set.VersionId), made $($set.BackupTime.ToString('d MMMM yyyy, HH:mm'))"
}
if (-not (Test-Path $target)) { throw "$target is still not there." }
$after = Get-Number
# An empty folder that was saved last night would otherwise pass for a restore that worked.
if (-not $after -or ($after -eq $before -and -not $Replace)) { throw "Nothing came back: this backup has no file that is missing from $Folder now. Look for another one with -List." }
if ($Replace -and (Get-Picture) -eq $picture) { throw "Nothing has changed: every file in $Folder is the same as before. Either this backup has the same files, or it has none. Look for another one with -List." }
"  OK  $target has $after files now, and had $before"
