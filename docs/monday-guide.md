# The Monday report: a one-page guide

For whoever looks after the computers at Kelip Lighting. One command asks all three machines how they are and puts the answers on one page. What has to be done comes first.

```powershell
.\scripts\Start-Office.ps1
.\scripts\13-Monday-Report.ps1
```

It only looks and changes nothing. The page opens in the browser and is saved in `results\monday`.

Has the office been off for more than a day? Then the backup shows as too old until DC01 has caught up. `10-Set-Backup.ps1` makes a new one at once.

## What it looks at, and when it speaks up

| | Today | This week |
|---|---|---|
| Updates | One for security is missing, or a machine waits for a restart | Another one is missing, or somebody switched one off by hand |
| Disks | Less than 10% free | Less than 20% free |
| Accounts | | Nobody has used one for more than 45 days |
| Backup | One of the two copies failed, or is older than 26 hours | |
| Windows trials | One has ended | One ends within 30 days |
| The report itself | A machine gives no answer, or a question could not be answered | |

The numbers are in `monday\monday.psd1`. How old a backup may be is there too, and once more in `backup\backup.psd1`, for DC01 itself.

A machine that says nothing is on the page as a problem. Otherwise a machine that is broken would look like one that is fine.

## What to do about it

| You see | What to do |
|---|---|
| Updates are missing | Run `.\scripts\14-Install-Updates.ps1`. It first checks that the last backup of DC01 is good. Then it does one machine at a time. LX01 and PC01 have no backup, because the scripts can build them again. (A new LX01 starts without the copies of the folders.) A saved point from just before is the quickest way back if an update breaks something. |
| `KB2267602`, Defender's list of viruses | A new one comes out several times a day, so an office that was off nearly always misses one. Script 14 installs it in under a minute. |
| Updates with new licence terms | The script leaves these to you, because somebody has to read the terms first. |
| A disk is filling up | Find out what is growing before you delete anything. On a Windows machine, start with Settings > System > Storage. |
| An account that nobody uses | Ask the manager of that department. If the person has left, fill in their last day in `staff\staff.csv` and run `6-Update-Staff.ps1`. |
| The backup is not in order | See the [backup guide](backup-guide.md). |

Afterwards run the report again. The work is done when the page says so, and not before.

## What it leaves out

- **Drivers and previews.** Windows offers them, but nobody has to install them.
- **Updates that Ubuntu is still holding back.** Ubuntu gives some updates to a few machines first. They show up when it is LX01's turn.
- **How late LX01 is.** The update command there doesn't show when an update came out, so every security update counts for today.
- **PCs that are off.** PC01 has to be on, or the page shows it as a problem. In a real office the PCs would send their answers themselves, with a tool such as Intune.

## Where the numbers come from

| Choice | The advice |
|---|---|
| A security update is late after 14 days | [Cyber Essentials](https://www.ncsc.gov.uk/files/cyber-essentials-requirements-for-it-infrastructure-v3-3.pdf) in Britain gives 14 days for critical and high-risk ones, and advises it for all. |
| 45 days without a log-on | [CIS Control 5.3](https://cas.docs.cisecurity.org/en/latest/source/Controls5/) says to lock or delete an account after 45 days. |
| 10% and 20% of a disk | Our own choice. |

Looked up on 26 December 2026.
