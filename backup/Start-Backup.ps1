# Runs inside DC01 every night, started by Windows' own task planner. Makes two copies and writes down how each one went.
#   Disk   all of DC01 on its second disk, with Windows Server Backup: the folders, the accounts, the house rules and
#          Windows itself. Only the parts that changed are copied, so the first backup takes the longest
#   LX01   only the folders, on another machine. DC01 can add a copy there, but never read, change or delete one
# If one copy fails, the other is still made.

$ErrorActionPreference = 'Stop'
$settings = Import-PowerShellDataFile "$PSScriptRoot\backup.psd1"
$log      = "$PSScriptRoot\backup-log.csv"
$frozen   = "$PSScriptRoot\frozen"
$parcel   = "$PSScriptRoot\parcel.tar"
$busy     = "$PSScriptRoot\busy.txt"      # is only here while a backup runs. If it is here at another time, that backup was cut off

function Save-Copy ([string]$Copy, [scriptblock]$Work) {
    $start = Get-Date
    try { $detail = & $Work; $result = 'good' } catch { $detail = $_.Exception.Message -replace '\s+', ' '; $result = 'failed' }
    [pscustomobject]@{
        Time    = $start.ToString('yyyy-MM-dd HH:mm:ss')
        Copy    = $Copy
        Result  = $result
        Minutes = [math]::Round(((Get-Date) - $start).TotalMinutes, 1)
        Detail  = "$detail".Substring(0, [math]::Min(300, "$detail".Length))
    } | Export-Csv $log -Append -NoTypeInformation -Encoding UTF8
}

# A backup that was cut off can leave its frozen picture of the disk behind. The second line of busy.txt says which one it is.
# If it can't be removed, make tonight's backup all the same.
try {
    $left = if (Test-Path $busy) { Get-Content $busy | Select-Object -Skip 1 -First 1 }
    if ($left) { Get-CimInstance Win32_ShadowCopy | Where-Object ID -eq $left | Remove-CimInstance }
} catch { }
(Get-Date).ToString('yyyy-MM-dd HH:mm:ss') | Set-Content $busy

Save-Copy 'Disk' {
    $disk = Get-Volume | Where-Object FileSystemLabel -eq 'Office backup'
    if (-not $disk) { throw 'The backup disk is not there.' }
    $place = $disk.Path.TrimEnd('\')
    $start = Get-Date
    $said  = & wbadmin.exe start backup "-backupTarget:$place" -allCritical -quiet | Out-String
    $code  = $LASTEXITCODE
    # Don't take its word for it: is there really a new backup on the disk?
    $sets = @(Get-WBBackupSet -BackupTarget (New-WBBackupTarget -Volume (Get-WBVolume -AllVolumes | Where-Object VolumeLabel -eq 'Office backup')) -WarningAction SilentlyContinue | Sort-Object BackupTime)
    if ($code -ne 0 -or -not $sets -or $sets[-1].BackupTime -lt $start.AddMinutes(-1)) {
        $why = @($said -split '\r?\n' | Where-Object { $_ -match 'ERROR|failed|not enough' }) -join ' '
        throw "Windows Server Backup stopped with code $code. $why"
    }
    if ($sets.Count -gt $settings.KeepOnDisk) {
        & wbadmin.exe delete backup "-backupTarget:$place" "-keepVersions:$($settings.KeepOnDisk)" -quiet | Out-Null
    }
    "version $($sets[-1].VersionId), $([math]::Round((Get-Volume -Path $disk.Path).SizeRemaining / 1GB)) GB still free"
}

Save-Copy 'LX01' {
    # A frozen picture of the disk, so that a file somebody has open is copied too.
    $picture = Invoke-CimMethod Win32_ShadowCopy -MethodName Create -Arguments @{ Volume = 'C:\' }
    if ($picture.ReturnValue -ne 0) { throw "Windows could not freeze the disk (code $($picture.ReturnValue))." }
    Add-Content $busy $picture.ShadowID
    $shadow = Get-CimInstance Win32_ShadowCopy | Where-Object ID -eq $picture.ShadowID
    try {
        if (Test-Path $frozen) { cmd.exe /c rmdir $frozen }
        cmd.exe /c mklink /d $frozen "$($shadow.DeviceObject)\" | Out-Null
        $inside = $frozen + $settings.Folder.Substring(2)
        $files  = @([IO.Directory]::EnumerateFiles("\\?\$inside", '*', 'AllDirectories')).Count      # \\?\ is for very long names
        & tar.exe -cf $parcel -C $inside .
        if ($LASTEXITCODE -ne 0) { throw 'Could not pack the folders.' }
        $packed = $true
    }
    finally {
        if (Test-Path $frozen) { cmd.exe /c rmdir $frozen }      # only the link, never what it points to
        $shadow | Remove-CimInstance
        if (-not $packed) { Remove-Item $parcel -ErrorAction SilentlyContinue }      # half a parcel would only fill the disk
    }
    try {
        $mine  = (Get-FileHash $parcel).Hash
        $size  = (Get-Item $parcel).Length
        # LX01 answers with the fingerprint of what arrived. cmd passes the file on as it is, and PowerShell would change it.
        $reply = cmd.exe /c "ssh.exe -i `"$PSScriptRoot\lx01-key`" -o BatchMode=yes -o ConnectTimeout=10 -o `"UserKnownHostsFile=$PSScriptRoot\known-hosts`" office-backup@$($settings.LX01) < `"$parcel`" 2>&1" | Out-String
        if ($LASTEXITCODE -ne 0) { throw "LX01 did not take the copy. $($reply -replace '@{3,}')" }
        if ($reply -notmatch $mine) { throw 'What arrived on LX01 is not the same as what was sent.' }
        "$files files, $([math]::Round($size / 1MB, 1)) MB, $(($reply.Trim() -split '\s+')[-1])"
    }
    finally { Remove-Item $parcel -ErrorAction SilentlyContinue }
}

Remove-Item $busy
