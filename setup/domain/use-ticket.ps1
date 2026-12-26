# Runs inside PC01. Joins the domain with the ticket that DC01 wrote. It works from the next start.

$ErrorActionPreference = 'Stop'
$office = Import-PowerShellDataFile C:\Office\office.psd1

# From now on PC01 asks DC01 for names. That is also how it finds the domain controller.
$card = (Get-NetAdapter -Physical | Select-Object -First 1).ifIndex
Set-DnsClientServerAddress -InterfaceIndex $card -ServerAddresses $office.Machines.DC01.Address

$said = djoin.exe /requestodj /loadfile C:\Office\ticket.txt /windowspath $env:SystemRoot /localos
Remove-Item C:\Office\ticket.txt
if ($LASTEXITCODE -ne 0) { throw "Could not use the ticket: $said" }
'  OK  PC01 used the ticket and asks DC01 for names'
