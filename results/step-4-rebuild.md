# Step 4: all of DC01 built again

Done once on 26 December 2026, in the set-up screens and not by a script, with the steps in [the backup guide](../docs/backup-guide.md#build-all-of-dc01-again). DC01 was switched off without warning and got a new, empty disk. The second disk, with the backup from 16:13 that day, stayed where it was.

| When | What happened |
|---|---|
| 16:32 | DC01 started from Microsoft's disc, with an empty disk |
| 16:35 | The restore began |
| 16:40 | "Your computer has been restored" |
| 16:41 | DC01 answered again |

So it took nine minutes, and about six and a half of those were the restore and the start.

## Before and after

The same questions were asked before the disk was taken away and after the restore. For the first four, everything was put into one fingerprint: names, ID numbers, group members, version numbers, what is in each file and who may open it.

| | Before | After | The same? |
|---|---|---|---|
| Accounts, with their groups and ID numbers | 25 | 25 | yes |
| Groups | 56 | 56 | yes |
| Sets of house rules | 6 | 6 | yes |
| Files in the department folders, and who may open them | 200 | 200 | yes |
| Shared folders | 7 | 7 | yes |
| Windows version and updates | 26100.34034 | 26100.34034 | yes |
| Nightly backup | 21:00 | 21:00 | yes |
| Does DC01 trust PC01? | yes | no | **no** |

PC01 had got a new secret about five minutes after that backup, in the test of the five faults. The rebuilt DC01 only knew the old one, so it refused PC01 with the error 0xc000006a. The repair from [ticket 2](../tickets/2-trust-relationship.md) was one line on PC01 and a restart, and took about half a minute.

## Does the office work on the rebuilt DC01?

Yes. Four of the tests were run on it, straight after the repair of PC01:

| Test | Right answers |
|---|---|
| Step 1, the network | 18 of 18 |
| Step 2, the staff accounts | 23 of 23 |
| Step 3, the house rules | 17 of 17 |
| Step 4, the backup | 22 of 22 |

`6-Update-Staff.ps1 -Practice` and `8-Set-House-Rules.ps1 -Practice` found nothing to change either, so the accounts and rules are still the ones in the lists.

## Does the backup start by itself?

Tried on the rebuilt DC01 with another time than 21:00, so that nobody had to wait for the evening.

| Set to | DC01 at that time | Started by itself | Disk | LX01 |
|---|---|---|---|---|
| 17:20 | on | 17:20 | good | good |
| 17:30 | off until 17:31 | 17:37 | good | good |

## What this doesn't show

The new disk was a virtual one of the same size, in the same virtual machine. Other hardware can need its own drivers first. The restore screen has a button for those.
