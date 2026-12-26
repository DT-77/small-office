#Requires -Version 5.1

<#
.SYNOPSIS
    Sets up a nightly backup of DC01 in two places, and makes the first one.
.DESCRIPTION
    1. Gives DC01 a second disk, if it has none yet. DC01 is switched off and on for that.
    2. Prepares DC01: Windows Server Backup, the disk, a key for LX01 and a task for every night.
    3. Prepares LX01: a place for the second copy, and a door that only takes copies in.
    4. Puts made-up files in the department folders that are still empty.
    5. Runs the nightly task once, the same way Windows will, and shows how it went.
    The choices are in backup\backup.psd1, and docs\backup-guide.md explains them. A second run changes
    nothing, but it does make one more backup.
.EXAMPLE
    .\scripts\10-Set-Backup.ps1
#>
[CmdletBinding()]
param()

. "$PSScriptRoot\lib\Office.ps1"
$office   = Get-Office
$from     = Join-Path $office.Repo 'backup'
$settings = Import-PowerShellDataFile "$from\backup.psd1"

Write-Step 'Is everything on?'
foreach ($name in 'LX01', 'DC01') {
    if (-not (Test-MachineRunning $name)) { throw "$name is off. Run .\scripts\Start-Office.ps1 first." }
    Wait-Until "$name is ready" 5 { if ($name -eq 'LX01') { Test-LinuxReady } else { Test-WindowsReady $name } }
}

# 1. The second disk.
Write-Step 'The backup disk'
$file = Get-MachineFile DC01
if (Select-String -Path $file -Pattern '^nvme0:1\.present' -Quiet) { Write-Good 'DC01 has its second disk' }
else {
    if (Test-WindowOpen DC01) { throw 'DC01 is open in a VMware window, and it needs a second disk. Close the window first and choose Run in Background.' }
    # A saved point can still need an older backup disk, so that one stays and the new one gets another number.
    $folder = Split-Path $file
    $number = 1
    while ((Test-Path "$folder\DC01-backup$number.vmdk") -and (Select-String -Path "$folder\DC01.vmsd" -Pattern "DC01-backup$number" -Quiet)) { $number++ }
    $disk = "DC01-backup$number.vmdk"
    if (Test-Path "$folder\DC01-backup$number*.vmdk") {
        # No saved point needs this one, but there can be backups on it. So it moves out of the way and is not deleted.
        $safe = New-Item -ItemType Directory (Join-Path $office.MachinesPath "DC01-old-backup-$(Get-Date -Format yyyyMMdd-HHmmss)")
        Move-Item "$folder\DC01-backup$number*.vmdk" $safe
        Write-Note "An older backup disk was still here. It is in $safe now"
    }
    & (Join-Path $office.VMware 'vmware-vdiskmanager.exe') -c -s "$($settings.DiskGB)GB" -a nvme -t 0 -q "$folder\$disk" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Could not make the disk.' }
    Invoke-VMrun stop DC01 soft | Out-Null
    'nvme0:1.present = "TRUE"', "nvme0:1.fileName = `"$disk`"" | Out-File -Encoding ascii -Append $file
    Invoke-VMrun start DC01 nogui | Out-Null
    Wait-Until 'DC01 has a second disk and is back' 10 { Test-WindowsReady DC01 }
}

# 2. DC01. It learns who LX01 is from the laptop, so nobody else can pretend to be LX01.
Write-Step 'Setting up the backup'
$here = New-Item -ItemType Directory -Force (Join-Path $env:TEMP 'office-backup')
$text = [IO.File]::ReadAllText("$from\backup.psd1") -replace '(?m)^\}', "    LX01       = '$($office.Network.Router)'`r`n}"
[IO.File]::WriteAllText("$here\backup.psd1", $text)
[IO.File]::WriteAllText("$here\known-hosts", "$($office.Network.Router) $((Invoke-OnLinux 'cut -d " " -f 1,2 /etc/ssh/ssh_host_ed25519_key.pub').Trim())`n")
try { Invoke-VMrun directoryExistsInGuest DC01 'C:\Office\Backup' -Inside | Out-Null }      # "no" counts as an error for VMware
catch { Invoke-VMrun createDirectoryInGuest DC01 'C:\Office\Backup' -Inside | Out-Null }
Copy-ToWindows DC01 "$here\backup.psd1" 'C:\Office\Backup\backup.psd1'
Copy-ToWindows DC01 "$here\known-hosts" 'C:\Office\Backup\known-hosts'
foreach ($script in 'Start-Backup.ps1', 'Get-BackupState.ps1') { Copy-ToWindows DC01 "$from\$script" "C:\Office\Backup\$script" }
Remove-Item $here -Recurse
$said = Invoke-OnWindows DC01 "$from\Set-Backup.ps1"
Show-Answers ($said -notmatch '^KEY ')
$key = "$(($said -match '^KEY ') -replace '^KEY ')"
# This text goes into a script that runs as root on LX01. If DC01 is ever taken over, it must not bring commands along.
if ($key -cnotmatch '\Assh-ed25519 [A-Za-z0-9+/=]{68} office-backup@dc01\z') { throw 'DC01 gave something that is not a key.' }

# 3. LX01.
$words = @{ KEEP_DAYS = "$($settings.KeepDays)"; DC01 = $office.Machines.DC01.Address; KEY = $key; KEEP_COPY = [IO.File]::ReadAllText("$from\keep-copy.sh").TrimEnd() }
$text  = [IO.File]::ReadAllText("$from\set-lx01.sh")
foreach ($word in $words.Keys) { $text = $text.Replace("{{$word}}", $words[$word]) }
Show-Answers (Invoke-OnLinuxAsRoot $text)

# 4. Something to lose, and the first backup.
Show-Answers (Invoke-OnWindows DC01 "$from\example-files.ps1")
Start-OfficeBackup
Write-Step 'Next: .\scripts\12-Test-Backup.ps1'
