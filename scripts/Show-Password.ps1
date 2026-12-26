#Requires -Version 5.1

<#
.SYNOPSIS
    Shows the password of a machine, or the first password of a new staff member.
.DESCRIPTION
    The scripts make a random password for each machine and each new account. They are stored encrypted
    in C:\SmallOffice\private, and only your Windows account on this laptop can read them.
    A first password works once: Windows asks for a new one at the first log-on.
.PARAMETER Name
    LX01, DC01 or PC01, or the account of a staff member, such as aisyah.rahman.
    DC01-repair is the password for starting DC01 when its accounts are broken.
.EXAMPLE
    .\scripts\Show-Password.ps1 DC01
.EXAMPLE
    .\scripts\Show-Password.ps1 aisyah.rahman
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Name)

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
if (-not (Test-Path (Join-Path $office.PrivatePath "$Name-password.xml"))) { throw "There is no password for '$Name'." }

# PC01 has its own kelipadmin, next to the one of the domain. The .\ in front picks its own.
$account = switch ($Name) {
    'PC01'                                { ".\$($office.Admin)" }
    { $_ -in 'LX01', 'DC01' }             { $office.Admin }
    'DC01-repair'                         { '.\Administrator, only when DC01 starts in repair mode' }
    default                               { "$Name, for the first log-on only" }
}
Write-Note "Account:  $account"
Write-Note "Password: $(Get-MachinePassword $Name)"
