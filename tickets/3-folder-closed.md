# Ticket 3: a department folder is closed for one person

| | |
|---|---|
| From | Jun Jie, Design |
| Said | "Since this morning I can't open the Design folder. My colleagues can." |
| How bad | Medium. One person can't work, and it may also be on purpose, so ask before opening it again |

## From the complaint to the cause

1. **One person or everybody?** The colleagues can open it, so the folder and DC01 are fine.
2. **Which groups is this person in?** The folder only opens for the group Design. `Get-ADPrincipalGroupMembership junjie.lim` on DC01 doesn't show that group.
3. **What should it be?** `staff\staff.csv` says that Jun Jie is in Design. `6-Update-Staff.ps1 -Practice` compares the list with the accounts and shows the difference.

What the machines said: `Groups of junjie.lim: Domain Users. The folder: Allow Administrators FullControl, Allow Design Modify, Allow SYSTEM FullControl. The share: Allow Administrators Full, Allow Design Change`

## Cause

Somebody took Jun Jie out of the group by hand on DC01. The list was not changed.

## Repair

```powershell
.\scripts\6-Update-Staff.ps1 -Practice
.\scripts\6-Update-Staff.ps1
```

This also writes the correction in the log of the real accounts. When it is only practice, use `16-Break-Something.ps1 -Repair`, which keeps it out.

Then Jun Jie logs off and on again, because Windows only looks at the groups when somebody logs on.

The repair took 0:08 by script. Afterwards: `Groups of junjie.lim: Domain Users, Design. The folder: Allow Administrators FullControl, Allow Design Modify, Allow SYSTEM FullControl. The share: Allow Administrators Full, Allow Design Change`

## What to tell Jun Jie

"You had been taken out of the Design group, and the staff list says that you belong in it. Log off and on once, and the folder opens again."

## So that it doesn't come back

Changes go through the list and not by hand. Who did it can be found on DC01: event 4729 in the Security log says who took somebody out of a group.
