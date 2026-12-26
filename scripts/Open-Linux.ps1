#Requires -Version 5.1

<#
.SYNOPSIS
    Opens a command line on LX01. Type exit to come back.
.DESCRIPTION
    Uses SSH with the key that 2-Build-Linux.ps1 made. The firewall on LX01 only accepts
    this from the laptop and from inside the office.
.EXAMPLE
    .\scripts\Open-Linux.ps1
#>
[CmdletBinding()]
param()

. "$PSScriptRoot\lib\Office.ps1"
$office  = Get-Office
$address = Invoke-VMrun readVariable LX01 guestVar, ip
& ssh.exe -i (Join-Path $office.PrivatePath 'lx01-key') -o "UserKnownHostsFile=$(Join-Path $office.PrivatePath 'known-hosts')" "$($office.Admin)@$address"
