# Runs inside DC01. Prepares the second disk, the key for LX01 and the nightly task. A second run changes nothing.
$ErrorActionPreference = 'Stop'
$folder   = 'C:\Office\Backup'
$settings = Import-PowerShellDataFile "$folder\backup.psd1"
$changes  = 0
function Say ([string]$What) { "  OK  $What"; $script:changes++ }

# 1. Windows' own backup program.
if ((Get-WindowsFeature Windows-Server-Backup).InstallState -ne 'Installed') {
    Install-WindowsFeature Windows-Server-Backup -WarningAction SilentlyContinue | Out-Null
    Say 'Windows Server Backup is switched on'
}

# 2. The second disk. Only a disk that is completely empty is ever formatted. It gets no drive letter, so nobody
# saves something there by accident. A disk that dropped out comes back first: it can be the one with the backups.
Get-Disk | Where-Object { $_.IsOffline -and -not $_.IsBoot } | ForEach-Object {
    Set-Disk $_.Number -IsOffline $false
    Start-Sleep -Seconds 5
    Say 'A disk that had dropped out is back'
}
if (-not (Get-Volume | Where-Object FileSystemLabel -eq 'Office backup')) {
    # A run that was cut off here can leave a disk that is set up but has no file system yet. That one counts as empty too.
    $disk = @(Get-Disk | Where-Object { -not $_.IsBoot -and -not $_.IsSystem -and -not ($_ | Get-Partition -ErrorAction SilentlyContinue | Get-Volume -ErrorAction SilentlyContinue | Where-Object FileSystem) })
    if ($disk.Count -ne 1) { throw "There should be one empty disk, and there are $($disk.Count)." }
    # A damaged disk looks just as empty as a new one. If good backups were ever made here, a person has to decide.
    $log = "$folder\backup-log.csv"
    if ((Test-Path $log) -and (Import-Csv $log | Where-Object { $_.Copy -eq 'Disk' -and $_.Result -eq 'good' })) {
        throw "Windows can't read the second disk, and there were good backups on it. Nothing was changed. Try to save them first, for example with chkdsk. If this really is a new disk, delete $log on DC01 and run this again."
    }
    if ($disk[0].PartitionStyle -ne 'RAW') { Clear-Disk $disk[0].Number -RemoveData -RemoveOEM -Confirm:$false }
    Initialize-Disk $disk[0].Number -PartitionStyle GPT -ErrorAction SilentlyContinue
    New-Partition $disk[0].Number -UseMaximumSize | Format-Volume -FileSystem NTFS -NewFileSystemLabel 'Office backup' -Confirm:$false | Out-Null
    Say 'The second disk is ready for backups'
}

# 3. A key that opens one door on LX01. Only the system and the admins can read it.
if (-not (Test-Path "$folder\lx01-key")) {
    cmd.exe /c "ssh-keygen.exe -q -t ed25519 -N `"`" -C office-backup@dc01 -f $folder\lx01-key"
    if ($LASTEXITCODE -ne 0) { throw 'Could not make the key for LX01.' }
    Say 'DC01 has a key for LX01'
}
# Start from an empty list. Whoever makes a file keeps a right of their own, and SSH refuses a key like that.
$rights = 'O:BAG:SYD:PAI(A;;FA;;;SY)(A;;FA;;;BA)'
$acl    = Get-Acl "$folder\lx01-key"
if ($acl.Sddl -ne $rights) {
    $acl.SetSecurityDescriptorSddlForm($rights)
    Set-Acl "$folder\lx01-key" $acl
    Say 'Only the system and the admins can read that key'
}

# 4. The nightly task. It runs as the system itself, so there is no password in it.
$name    = 'Office backup'
$command = "-NoProfile -ExecutionPolicy Bypass -File $folder\Start-Backup.ps1"
$task    = Get-ScheduledTask $name -ErrorAction SilentlyContinue
if (-not $task -or $task.Actions[0].Arguments -ne $command -or ([datetime]$task.Triggers[0].StartBoundary).ToString('HH:mm') -ne $settings.Time) {
    $when = @{
        Action    = New-ScheduledTaskAction -Execute powershell.exe -Argument $command
        Trigger   = New-ScheduledTaskTrigger -Daily -At $settings.Time
        Principal = New-ScheduledTaskPrincipal -UserId SYSTEM -RunLevel Highest
        Settings  = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Hours 4) -MultipleInstances IgnoreNew
    }
    Register-ScheduledTask $name @when -Force | Out-Null
    Say "The backup runs every night at $($settings.Time)"
}
if (-not $changes) { 'Nothing to do on DC01.' }
"KEY $(Get-Content "$folder\lx01-key.pub")"
