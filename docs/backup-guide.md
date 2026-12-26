# Backup: a one-page guide

For whoever looks after the files at Kelip Lighting. DC01 makes a backup by itself every night at 21:00. If it was off at that time, it catches up some minutes after the next start. That takes about three minutes, and the scripts wait for it.

## Two copies, for two kinds of bad day

| | The disk copy | The LX01 copy |
|---|---|---|
| What is in it | All of DC01: the folders, the accounts, the house rules and Windows itself | The department folders |
| Where it is | DC01's second disk. It has no drive letter, so nobody saves anything there by accident | LX01, another machine |
| Good for | A folder that somebody deleted, or a DC01 that doesn't start any more | DC01 and its second disk are both gone, or somebody took DC01 over |
| Who may open what | Comes back too | Is not in it. The restore script gives a department folder its usual rights again |
| How long it stays | The last 35 backups, or fewer if the disk fills up. An extra backup counts too | 35 days, and the last 7 always stay |

DC01 can hand a copy in at LX01, but its key can't read, change or delete one there. Ransomware on DC01 would have to break into LX01 as well before it could reach those copies.

## Bring a folder back

```powershell
.\scripts\Start-Office.ps1
.\scripts\11-Restore-Folder.ps1 Design
```

Files that are still in the folder stay as they are, and nothing is ever deleted. The last line says how long it took.

| What you want | What to add |
|---|---|
| See which backups there are | `-List` |
| Take an older one | `-Version` and its name from the list |
| Use the copy on LX01 | `-From LX01` |
| Put old versions back over files that are still there, for example after ransomware | `-Replace`. It asks first, because later changes are lost |

After ransomware, first find out when it came in, and take a backup from before that day. If DC01 had to be built again, the newest copy on LX01 is from the new, empty DC01, so choose an older one.

The copy on LX01 doesn't know who may open what. If a folder inside a department folder was only for a few people, close it again after a restore from LX01.

## Build all of DC01 again

For when Windows on DC01 doesn't start any more or its disk is broken, and the second disk is still good. Nobody can log on at a new PC until this is done, so tell people first.

1. Put in a new, empty disk that is at least as big as the old one, and Microsoft's Windows Server disc. Leave the backup disk where it is.
2. Start DC01 from the disc, and press a key when it asks. Choose the language, then **Repair my PC**. Don't choose Install.
3. Choose the keyboard, then **Troubleshoot** and **System Image Recovery**.
4. It suggests the newest backup. The time on the screen is not Singapore time. If it says GMT-8:00, add 16 hours. For an older one, choose **Select a system image**.
5. Go on to **Finish**. It warns that all disks will be formatted. The backup disk is left alone, and **Exclude disks** shows that.
6. DC01 restarts by itself. Take the disc out.

Then look at these four things:

| What | How |
|---|---|
| Are the house rules there? | `Get-SmbShare SYSVOL` on DC01 has to find the folder, and event 4602 in the DFS Replication log says that it is ready. If neither is there after a few minutes, follow [Microsoft's page](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/forest-recovery-guide/ad-forest-recovery-authoritative-recovery-sysvol) about `msDFSR-Options`. In the try-out it was ready within a minute, without that. |
| Can people log on at every PC? | A PC that got a new secret after that backup is refused. [Ticket 2](../tickets/2-trust-relationship.md) has the repair, one line on that PC. |
| What is missing since that night? | `6-Update-Staff.ps1 -Practice` and `8-Set-House-Rules.ps1 -Practice` compare DC01 with the lists. Passwords that were changed since then are the old ones again. If LX01 has a newer copy of the folders, take the files from there. |
| Is there a new backup? | Run `10-Set-Backup.ps1`. Until then, the Monday report says that the last backup was cut off. The rebuilt DC01 comes from the middle of that backup, so it doesn't know that it ended well. |

If somebody took DC01 over, don't trust its second disk either. Then DC01 has to be built from nothing with the scripts and the lists, and the folders come from LX01.

## If something looks wrong

| You see | What to do |
|---|---|
| `failed`, `too old` or `never made` in the Monday report | Run `.\scripts\10-Set-Backup.ps1`. It repairs the set-up, makes a backup and shows what went wrong. |
| `The last backup was cut off` | DC01 stopped in the middle of it, for example because the laptop crashed. Run `.\scripts\10-Set-Backup.ps1`. `Stop-Office.ps1` waits for a backup, so it doesn't cause this. |
| `are not the ones in this project` | You went back to a saved point that is older than the scripts. Run `.\scripts\10-Set-Backup.ps1`. |
| `DC01 is making its backup right now` | Nothing is wrong. Windows can't restore while it makes a backup, so the script waits. |
| `is damaged. Take an older one` | That copy on LX01 is no longer what DC01 sent. Take the one before it, and check LX01's disk. |
| `Windows can't read the second disk` | The disk is damaged. The script leaves it alone, because there can be backups on it. Try `chkdsk` on DC01 first. The copies on LX01 are still there. |
| `Nothing has changed` | With `-Replace`: that backup has the same files as now, or none. Use `-List` and take an older one. |
| The folder was not in that backup, or `Nothing came back` | It was already gone or empty that night. Use `-List` and take an older one. |

## What this backup is not

- **It is not a saved point in VMware, and a saved point is not a backup.** Saved points are on the same disk of the same laptop. Going back to one also takes both backups back to that day.
- **It is not offline, and it is not encrypted.** Both copies are on machines that are switched on. The advice below asks for one that is not, such as a drive that is only connected during the backup.
- **It is not in another building.** Everything here runs on one laptop, so a real office would also need a copy somewhere else. A fire or a thief takes DC01 and LX01 together.
- **It doesn't protect PC01.** Staff keep their files in the department folders, and a PC can be built again.
- **Nobody hears about a failed backup at night.** It is on the next Monday report. A real office would want a message the same morning.
- **The accounts and house rules are only on the disk copy.** Whoever takes over DC01 can also wipe that disk. The lists in `staff` and `rules` can make the accounts and rules again, but everybody would get a new password.
- **LX01 has room for about a month of folders up to 0.8 GB.** Every copy is a full one. When there is no room, LX01 refuses the copy and the Monday report says so.

## Where the numbers come from

Looked up on 26 December 2026.

| Choice | The advice |
|---|---|
| Two copies, one on another machine | The [NCSC](https://www.ncsc.gov.uk/guidance/mitigating-malware-and-ransomware-attacks) says that ransomware goes for backups too, and asks for a copy that is offline. The one on LX01 is online, so this is only half of it. |
| At least a month of old copies | The [NCSC](https://www.ncsc.gov.uk/collection/10-steps/data-security) again, because a break-in is not always noticed quickly. |
| Try a restore | [CSA](https://isomer-user-content.by.gov.sg/36/47c6066b-71a7-449f-82e0-e8cf10ee126f/cyber-essentials-v202504.pdf) in Singapore says at least twice a year. `12-Test-Backup.ps1` does it in about six minutes. |
| A disk of its own instead of a shared folder | [Microsoft](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/wbadmin-start-backup) warns that each backup to a shared folder replaces the one before. |
