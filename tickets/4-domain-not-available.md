# Ticket 4: "your domain isn't available"

| | |
|---|---|
| From | Clara, Sales |
| Said | "Somebody restarted this PC, and now I can't log on. It says that my domain isn't available." |
| How bad | Medium. One PC |

## From the complaint to the cause

1. **Is DC01 on?** Colleagues can log on at other PCs, so it is. A log-on that works on this PC proves nothing, because Windows remembers the last person who used it. In a try-out that person still got in, and somebody else got this message.
2. **Can this PC reach it?** Log on as the PC's own admin (`.\kelipadmin`). `ping 10.84.20.10` works, and websites open too. So the network is fine.
3. **Can this PC find it?** `nslookup dc01.kelip.internal` says that there is no such name.
4. **Who did it ask?** `ipconfig /all` shows 1.1.1.1, a public name server. It knows every website and has never heard of this office.

What the machines said: `dc01.kelip.internal: no (dc01.kelip.internal : DNS name does not exist). dc01: 10.84.20.10. A log-on gets: We can't sign you in with this credential because your domain isn't available. Make sure your device is connected to your organization's network and try again. If you previously signed in on this device with another credential, you can sign in with that credential (code 1311). Website: 203.69.138.214. PC01 asks: 1.1.1.1, 1.0.0.1`

## Cause

Somebody gave PC01 a public name server, as many people do at home. A PC finds its domain controller by asking for its name, so it has to ask DC01.

It had been like that for a while. Until the restart, Windows still knew where DC01 was. The short name `dc01` even goes on working, because Windows also asks around on the local network. That makes this one confusing.

## Repair

On PC01, in PowerShell as admin:

```powershell
$card = (Get-NetAdapter -Physical).ifIndex
Set-DnsClientServerAddress -InterfaceIndex $card -ServerAddresses 10.84.20.10
Clear-DnsClientCache
nltest /dsgetdc:kelip.internal /force
```

The last line makes PC01 look for DC01 at once, and shows that it found it. Without it, PC01 can go on saying for some seconds that there is no log-on server.

The repair took 0:04 by script. Afterwards: `dc01.kelip.internal: 10.84.20.10. dc01: 10.84.20.10. A log-on gets: The user name or password is incorrect (code 1326). Website: 103.1.139.89. PC01 asks: 10.84.20.10`

That last answer is the right one here. The check logs on with a name that doesn't exist, and only DC01 can say that it is wrong.

## What to tell Clara

"That PC works again. Its network settings were wrong, and your password was fine all the time."

## So that it doesn't come back

Don't add the public one as a second address "to be safe" either. If DC01 is slow to answer once, Windows can switch to the second address and stay there for a while. Then this comes and goes, which is much harder to find. Staff are not admins on their PC, so they can't change this themselves.
