# Ticket 1: no website opens

| | |
|---|---|
| From | Priya, Sales |
| Said | "No website opens on my PC. Our shared folder still works." |
| How bad | High. DC01 answers name questions for the whole office, so everybody has this |

## From the complaint to the cause

1. **Ask first:** is it only you? If colleagues have it too, the fault is not on this PC.
2. **Is the way to the internet open?** `ping 1.1.1.1` works. So the cable, LX01 and the internet connection are fine.
3. **Do names work?** `nslookup dc01.kelip.internal` works, and `nslookup www.msftconnecttest.com` doesn't. The office knows its own names and has lost those of the internet.
4. **Who passes those questions on?** DC01. `Get-DnsServerForwarder` on DC01 shows an address where no machine is: 10.84.20.11 instead of 10.84.20.1.

What the machines said: `website name: no (www.msftconnecttest.com : DNS server failure). Straight to an address on the internet: works. Office name: 10.84.20.10`

## Cause

DC01 passes every question about the internet on to LX01. Somebody typed one digit too many in that address.

## Repair

On DC01, in PowerShell as admin:

```powershell
Set-DnsServerForwarder -IPAddress 10.84.20.1 -UseRootHint $false
Clear-DnsServerCache -Force
```

The repair took 0:04 by script. Afterwards: `website name: 23.2.20.215. Straight to an address on the internet: works. Office name: 10.84.20.10`

## What to tell Priya

"Websites open again. It wasn't your PC: nobody in the office could open them. If one still doesn't, close the browser and try once more."

## So that it doesn't come back

The right address is in `office.psd1`, and `5-Build-Domain.ps1` sets it again. Changing the name server on Priya's PC would look like a repair too. The websites would open, but after the next restart that PC couldn't find DC01 any more (see ticket 4).
