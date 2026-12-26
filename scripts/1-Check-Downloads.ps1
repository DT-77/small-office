#Requires -Version 5.1

<#
.SYNOPSIS
    Is the laptop ready, and are the three install files genuine?
.DESCRIPTION
    1. Checks free disk space, free memory and VMware.
    2. Downloads Ubuntu if it is not here yet.
    3. Moves the two Windows files from your Downloads folder to C:\SmallOffice\downloads.
    4. Checks that each file is exactly the one its maker published.
    Nothing else is changed, so you can run it as often as you like.
.EXAMPLE
    .\scripts\1-Check-Downloads.ps1
#>
[CmdletBinding()]
param()

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
$ready  = $true

Write-Step 'The laptop'
$diskFree   = [math]::Round((Get-PSDrive ($office.Folder[0])).Free / 1GB)
$memoryFree = [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB, 1)
$memoryUsed = ($office.Machines.Values | ForEach-Object { $_.MemoryMB } | Measure-Object -Sum).Sum / 1024
if ($diskFree -ge 80) { Write-Good "$diskFree GB of disk space is free (80 is enough to build the machines. The backup and saved points need more)" }
else { Write-Bad "Only $diskFree GB of disk space is free, and this needs about 80"; $ready = $false }
if ($memoryFree -ge $memoryUsed) { Write-Good "$memoryFree GB of memory is free (the office uses $memoryUsed)" }
else { Write-Note "$memoryFree GB of memory is free and the office uses $memoryUsed. Close some programs before you start all three machines." }
Write-Good "VMware is in $($office.VMware)"

foreach ($name in 'Ubuntu', 'WindowsServer', 'Windows11') {
    $wanted = $office.Downloads[$name]
    $file   = Join-Path $office.DownloadsPath $wanted.File
    $inBrowserFolder = Join-Path $env:USERPROFILE "Downloads\$($wanted.File)"
    Write-Step $name

    if (-not (Test-Path $file) -and (Test-Path $inBrowserFolder)) {
        Move-Item $inBrowserFolder $file
        Write-Good "Moved it from Downloads to $($office.DownloadsPath)"
    }
    if (-not (Test-Path $file) -and $wanted.ContainsKey('Url')) {
        Write-Note 'Downloading it (about 0.8 GB)...'
        & curl.exe --fail --location --progress-bar --output "$file.part" $wanted.Url
        if ($LASTEXITCODE -ne 0) { throw 'The download failed. Check the internet connection and run this again.' }
        Move-Item "$file.part" $file
    }
    if (-not (Test-Path $file)) {
        Write-Bad 'Not here yet. On this page, go to English (United States) and choose the ISO, 64-bit edition (not LTSC):'
        Write-Note $wanted.Page
        $ready = $false
        continue
    }

    # The size is quick to check. The fingerprint takes longer, but it catches any change at all.
    if ((Get-Item $file).Length -ne $wanted.Bytes) {
        Write-Bad 'The size is wrong, so the download is incomplete or it is a different version.'
        $ready = $false
        continue
    }
    if ($wanted.Sha256) {
        if ((Get-FileHash $file -Algorithm SHA256).Hash -eq $wanted.Sha256) { Write-Good 'Genuine: the fingerprint matches the published one' }
        else { Write-Bad 'The fingerprint does not match. Delete the file and download it again.'; $ready = $false }
    }
    else {
        # No published fingerprint, so check that Microsoft signed the set-up program on the disc.
        $drive = (Mount-DiskImage $file -PassThru | Get-Volume).DriveLetter
        $signature = Get-AuthenticodeSignature "${drive}:\setup.exe"
        Dismount-DiskImage $file | Out-Null
        if ($signature.Status -eq 'Valid' -and $signature.SignerCertificate.Subject -like '*O=Microsoft Corporation*') {
            Write-Good 'Right size, and Microsoft signed the set-up program'
        }
        else { Write-Bad 'The set-up program is not signed by Microsoft. Do not use this file.'; $ready = $false }
    }
}

if ($ready) { Write-Step 'Everything is ready. Next: .\scripts\2-Build-Linux.ps1' }
else { Write-Step 'Fix the lines marked NO, then run this again. LX01 only needs Ubuntu, so you can build that one already.' }
