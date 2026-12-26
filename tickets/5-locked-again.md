# Ticket 5: an account that keeps locking

| | |
|---|---|
| From | Hafiz, Sales |
| Said | "My account is locked. You opened it ten minutes ago, and it is locked again." |
| How bad | High. Hafiz can't work, and it may also be somebody guessing the password |

## From the complaint to the cause

1. **Don't just unlock it again.** Three wrong guesses lock an account here, so something is guessing.
2. **Where do the guesses come from?** On DC01, in PowerShell as admin, event 4740 in the Security log names the computer:

   ```powershell
   Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4740 } -MaxEvents 5 | Format-List TimeCreated, Message
   ```
3. **What on that computer?** Hafiz isn't logged on there, so it is not somebody typing. Look for places that keep a password: saved passwords (`cmdkey /list`), connected folders, services and scheduled tasks. Task Scheduler shows a task that runs every minute and asks DC01 for the staff names as Hafiz.

What the machines said: `locked: True, new wrong passwords: no, watched for 0 seconds, last locked at 19:27:31 from PC01`

## Cause

A forgotten task on PC01, "Label printer sync", fetched the staff names for a label printer. It kept a wrong password for Hafiz, and tried it three times every minute. For this exercise the password was made up. In real life it is usually an old one.

## Repair

On PC01, in PowerShell as admin, and then on DC01:

```powershell
Unregister-ScheduledTask 'Label printer sync'
```

```powershell
Unlock-ADAccount hafiz.osman
```

In that order. The other way round, the account is locked again within a minute. That is also why the check after the repair watches the account for 80 seconds: an account that is open right now proves nothing.

The repair took 0:06 by script. Afterwards: `locked: False, new wrong passwords: no, watched for 81 seconds, last locked at 19:27:31 from PC01`

## What to tell Hafiz

"Your account is open again and stays open. It was a forgotten program on another PC and not a person. You don't have to change your password."

## So that it doesn't come back

A task never runs with the password of a person. If a program needs an account, it gets one of its own that can only do that one thing.
