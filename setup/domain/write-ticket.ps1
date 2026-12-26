# Runs inside DC01. Writes a ticket that lets PC01 join the domain.
# This way no admin password of the domain is ever typed or stored on a staff computer.

$ErrorActionPreference = 'Stop'
$office = Import-PowerShellDataFile C:\Office\office.psd1
$drawer = "OU=Computers,OU=$($office.Company),$((Get-ADDomain).DistinguishedName)"

# A computer that was here before keeps its account and gets a new secret.
$place = if (Get-ADComputer -Filter "Name -eq 'PC01'") { '/reuse' } else { '/machineou', $drawer }
$said  = djoin.exe /provision /domain $office.Domain /machine PC01 $place /savefile C:\Office\ticket.txt
if ($LASTEXITCODE -ne 0) { throw "Could not write the ticket: $said" }
'  OK  DC01 wrote a ticket for PC01'
