#Requires -Version 5.1

<#
.SYNOPSIS
    Builds LX01, the Linux server that connects the office to the internet.
.DESCRIPTION
    1. Copies Ubuntu's ready-made disk and makes the copy bigger.
    2. Makes a random password and an SSH key.
    3. Fills in the three text files in setup\linux and puts them on a small set-up disc.
       Ubuntu reads them the first time it starts: who may log in, the network
       addresses and the firewall.
    4. Writes VMware's list of parts and starts LX01.
    5. Waits until Ubuntu has finished, then deletes the set-up disc and restarts.
    It takes about two minutes.
.PARAMETER Rebuild
    Delete the LX01 that is there now and build a new one. The copies of the backup on it are gone then.
.EXAMPLE
    .\scripts\2-Build-Linux.ps1
#>
[CmdletBinding()]
param([switch]$Rebuild)

. "$PSScriptRoot\lib\Office.ps1"
$office  = Get-Office
$name    = 'LX01'
$machine = $office.Machines[$name]
$image   = Join-Path $office.DownloadsPath $office.Downloads.Ubuntu.File
if (-not (Test-Path $image)) { throw 'Ubuntu is not downloaded yet. Run 1-Check-Downloads.ps1 first.' }

if ($Rebuild -and (Test-Path (Get-MachineFile $name))) {
    Write-Note 'LX01 holds the second copy of the backup. A new LX01 starts without any.'
    Write-Note 'Afterwards run 5-Build-Domain.ps1 and 10-Set-Backup.ps1 again, so that it knows DC01.'
    if ((Read-Host '      Type yes to go on') -ne 'yes') { throw 'Stopped. Nothing was changed.' }
}
Write-Step "Building $name"
$folder = New-MachineFolder $name $Rebuild

# 1. The disk. Ubuntu's file is squeezed for downloading, so VMware unpacks it into a normal one.
$disk = Join-Path $folder "$name.vmdk"
$diskTool = Join-Path $office.VMware 'vmware-vdiskmanager.exe'
& $diskTool -r $image -t 0 -q $disk | Out-Null
if ($LASTEXITCODE -eq 0) { & $diskTool -x "$($machine.DiskGB)GB" -q $disk | Out-Null }
if ($LASTEXITCODE -ne 0) { throw 'Could not make the disk.' }
Write-Good "Disk: up to $($machine.DiskGB) GB, but it only takes the space it uses"

# 2. The password and the key. Only a scrambled copy of the password goes to LX01.
$hash = Get-LinuxPasswordHash (Get-MachinePassword $name)
$key  = Join-Path $office.PrivatePath 'lx01-key'
if (-not (Test-Path $key)) { & ssh-keygen.exe -q -t ed25519 -N '""' -C 'small-office laptop' -f $key }
Remove-Item (Join-Path $office.PrivatePath 'known-hosts') -ErrorAction SilentlyContinue   # a new LX01 has a new identity
Write-Good 'Password and SSH key'

# 3. The set-up disc. Ubuntu looks for a disc called CIDATA.
$disc = New-SetupDisc $name 'setup\linux' -Label 'CIDATA' -Words @{
    ADMIN         = $office.Admin
    DOMAIN        = $office.Domain
    PASSWORD_HASH = $hash
    SSH_KEY       = Get-Content "$key.pub"
    ROUTER        = $office.Network.Router
    DC01          = $office.Machines.DC01.Address
    PC01          = $office.Machines.PC01.Address
    LAPTOP        = (Get-NetIPAddress -InterfaceAlias 'VMware Network Adapter VMnet8' -AddressFamily IPv4).IPAddress
    BUILD_ID      = "lx01-$(Get-Date -Format yyyyMMddHHmmss)"
}
Write-Good 'Set-up disc'

# 4. The parts. LX01 has two network cards: one outside, one in the office.
#    Ubuntu names a card after its slot, so these are always ens160 and ens192.
$parts = [ordered]@{
    'ethernet0.present'        = 'TRUE'
    'ethernet0.virtualDev'     = 'vmxnet3'
    'ethernet0.pciSlotNumber'  = '160'
    'ethernet0.connectionType' = 'nat'                  # shares the laptop's internet
    'ethernet0.addressType'    = 'generated'
    'ethernet1.present'        = 'TRUE'
    'ethernet1.virtualDev'     = 'vmxnet3'
    'ethernet1.pciSlotNumber'  = '192'
    'ethernet1.connectionType' = 'pvn'                  # the private office network
    'ethernet1.pvnID'          = $office.Network.Id
    'ethernet1.addressType'    = 'generated'
}
Add-Disc $parts 0 $disc
New-MachineFile $name 'ubuntu-64' $parts
Invoke-VMrun start $name nogui | Out-Null
Write-Good "$name is switched on"

# 5. Wait for Ubuntu, check that it had no problems, then restart without the set-up disc.
Wait-Until 'Ubuntu set itself up' 10 { Test-LinuxReady }
$report = Invoke-OnLinux 'cloud-init status --long; true' | Out-String
if ($report -notmatch 'extended_status: done') { throw "Ubuntu had a problem while setting itself up:`n$report" }
Complete-Machine $name
Wait-Until 'Restarted without the set-up disc' 5 { Test-LinuxReady }
Write-Step "$name is ready. Next: .\scripts\3-Build-Windows.ps1 DC01"
