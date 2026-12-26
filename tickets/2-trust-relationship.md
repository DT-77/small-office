# Ticket 2: can't log on at a PC

| | |
|---|---|
| From | Marcus, Management |
| Said | "I sat down at a different PC and can't log on. It says something about a trust relationship." |
| How bad | Medium. One PC, and Marcus can work at another one |

## From the complaint to the cause

1. **Is it the person or the PC?** Marcus can log on somewhere else, so the account and the password are fine.
2. **What does the message mean?** A PC has an account in the domain as well, with a secret that only the PC and DC01 know. If the two secrets differ, DC01 doesn't believe the PC any more.
3. **Check it on the PC,** in PowerShell as admin (`.\kelipadmin`). The quick tools, `Test-ComputerSecureChannel` and `nltest /sc_query:kelip.internal`, can still say that everything is fine, because the connection from before is open. So let the PC prove itself again:

   ```powershell
   klist -li 0x3e7 purge
   klist -li 0x3e7 get cifs/dc01.kelip.internal
   ```

   The first line throws away the tickets of the PC itself (not those of a person). The second asks DC01 for a new one. The error 0xc000006a means "wrong password", and that is the PC's own secret.

What the machines said: `PC01 asks DC01 for a new ticket and is refused, because its secret is wrong. nltest: Trusted DC Connection Status Status = 0 0x0 NERR_Success`

That is the trap: in the same moment, `nltest` says Success. In an earlier run it did give an error, but one about missing log-on servers, which points the wrong way too.

## Cause

The secret of PC01 was changed on DC01, and PC01 didn't know. In real life this happens after a PC goes back to an old saved point or an old image, or when two PCs get the same name.

## Repair

`16-Break-Something.ps1 -Repair` does it from the laptop, if that script caused the fault. DC01 writes a new ticket for PC01 (`djoin /provision /reuse`), PC01 uses it (`djoin /requestodj`) and restarts twice. No admin password of the domain is typed on a staff PC that way.

The usual way at a help desk is shorter, and it does need the password of an account that may change PC01. On PC01, in PowerShell as admin:

```powershell
Test-ComputerSecureChannel -Repair -Credential (Get-Credential)
```

`KELIP\kelipadmin` with the password of DC01 can be used here. A better office has a separate account for this that is not an admin of everything. This way was tried once as well, with such an account. Restart PC01 once afterwards.

The repair took 1:14 by script, including both restarts. Afterwards: `PC01 asks DC01 for a new ticket and gets a new ticket. nltest: Trusted DC Connection Status Status = 0 0x0 NERR_Success`

## What to tell Marcus

"You can log on at that PC again. Nothing was wrong with your password, so you don't have to change it."

## So that it doesn't come back

Never take PC01 or DC01 back to a saved point on its own. `Restore-Office.ps1` always takes all three machines back together for this reason.
