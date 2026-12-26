#Requires -Version 5.1

<#
.SYNOPSIS
    Builds one Windows machine: the server DC01 or the staff computer PC01.
.DESCRIPTION
    1. Asks you to accept Microsoft's licence terms, because Windows Setup will not ask.
    2. Makes an empty disk and a random password.
    3. Fills in the two files in setup\windows and puts them on a small set-up disc:
       the answers to Windows Setup's questions, and a script for the first start.
    4. Writes VMware's list of parts and starts the machine from Microsoft's disc.
    5. Waits while Windows installs itself, then deletes the set-up disc and restarts.
    It takes about 20 minutes. Run it once for DC01 and once for PC01.
.PARAMETER Name
    DC01 or PC01.
.PARAMETER Rebuild
    Delete the machine that is there now and build a new one.
.EXAMPLE
    .\scripts\3-Build-Windows.ps1 DC01
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('DC01', 'PC01')][string]$Name,
    [switch]$Rebuild
)

. "$PSScriptRoot\lib\Office.ps1"
$office      = Get-Office
$machine     = $office.Machines[$Name]
$windowsDisc = Join-Path $office.DownloadsPath $office.Downloads[$machine.Download].File
if (-not (Test-Path $windowsDisc)) { throw "$($machine.Edition) is not downloaded yet. Run 1-Check-Downloads.ps1 first." }

# 1. The licence terms are yours to accept, not the script's.
Write-Step "Building $Name with $($machine.Edition)"
Write-Note "Microsoft's licence terms are at https://www.microsoft.com/useterms"
if ((Read-Host '      Type yes if you accept them') -ne 'yes') { throw 'Stopped, because the licence terms were not accepted. Nothing was built.' }

# 2. An empty disk.
$folder = New-MachineFolder $Name $Rebuild
& (Join-Path $office.VMware 'vmware-vdiskmanager.exe') -c -s "$($machine.DiskGB)GB" -a nvme -t 0 -q (Join-Path $folder "$Name.vmdk") | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Could not make the disk.' }
Write-Good "Disk: up to $($machine.DiskGB) GB, but it only takes the space it uses"

# 3. The set-up disc. Windows Setup looks for a file called autounattend.xml on every disc.
$setupDisc = New-SetupDisc $Name 'setup\windows' -Label 'SETUP' -Words @{
    NAME     = $Name
    EDITION  = [string]$machine.EditionNumber
    COMPANY  = $office.Company
    ADMIN    = $office.Admin
    PASSWORD = Get-MachinePassword $Name
    ADDRESS  = $machine.Address
    ROUTER   = $office.Network.Router
    RANGE    = $office.Network.Range
    DOMAIN   = $office.Domain
}
Write-Good 'Password and set-up disc'

# 4. The parts. One network card, in the office only: the way out is through LX01.
$parts = [ordered]@{
    'ethernet0.present'        = 'TRUE'
    'ethernet0.virtualDev'     = 'e1000e'
    'ethernet0.connectionType' = 'pvn'
    'ethernet0.pvnID'          = $office.Network.Id
    'ethernet0.addressType'    = 'generated'
}
Add-Disc $parts 0 $windowsDisc
Add-Disc $parts 1 $setupDisc
Add-Disc $parts 2 (Join-Path $office.VMware 'windows.iso')      # VMware Tools
New-MachineFile $Name $machine.VMwareName $parts
Invoke-VMrun start $Name nogui | Out-Null
Write-Good "$Name is switched on"

# Microsoft's disc says "Press any key to boot from CD". Type a letter until that has passed.
foreach ($second in 1..20) {
    & (Join-Path $office.VMware 'vmcli.exe') (Get-MachineFile $Name) MKS sendKeySequence 'a' | Out-Null
    Start-Sleep -Seconds 1
}

# 5. Wait for first-start.ps1 to say that it is done, then restart without the discs.
Wait-Until 'Windows installed itself' 60 { Test-WindowsReady $Name }
Complete-Machine $Name
Wait-Until 'Restarted without the discs' 10 { Test-WindowsReady $Name }
if ($Name -eq 'DC01') { Write-Step 'DC01 is ready. Next: .\scripts\3-Build-Windows.ps1 PC01' }
else { Write-Step 'PC01 is ready. Next: .\scripts\4-Test-Office.ps1' }
