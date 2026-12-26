# How to run it

The scripts build all three machines from nothing. Back to the [main page](../README.md).

## How to run it

It needs VMware Workstation 17, Git for Windows, 80 GB of free disk space and 10 GB of free memory.

Fetch this folder with `git clone`, because Windows blocks scripts that come out of a downloaded ZIP file. Open PowerShell in the folder. If scripts were never allowed on this laptop, allow them once, and then start the first one:

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
.\scripts\1-Check-Downloads.ps1
```

The others start the same way, one after another:

1. `1-Check-Downloads.ps1` checks the laptop and the install files. It fetches Ubuntu itself. The two Windows trials come from Microsoft's own download pages. If one is missing, the script shows the page.
2. `2-Build-Linux.ps1` builds LX01 in about two minutes.
3. `3-Build-Windows.ps1 DC01`, then the same with `PC01`. DC01 took about eight minutes and PC01 about thirteen.
4. `4-Test-Office.ps1` goes into each machine, asks what it can reach from there and saves the answers in `results`.
5. `5-Build-Domain.ps1` makes DC01 the domain controller: the one machine that knows every account. It makes a group and a shared folder for each department and lets PC01 join.
6. `6-Update-Staff.ps1` makes the accounts match the list in `staff\staff.csv`. Run it with `-Practice` first. The [one-page guide](staff-guide.md) explains the list and the rules.
7. `7-Test-Staff.ps1` takes a made-up person through a first day, a job change and a last day, and checks what they can open each time.
8. `8-Set-House-Rules.ps1` sets the password, screen lock, USB and firewall rules for every PC from one file, `rules\house-rules.psd1`. Run it with `-Practice` first. The [one-page guide](rules-guide.md) explains every rule and where the numbers come from.
9. `9-Test-House-Rules.ps1` lets two made-up people try to break every rule on PC01. It takes about 17 minutes, and most of that is waiting.
10. `10-Set-Backup.ps1` gives DC01 a second disk and sets up a backup for every night, in two places. The [one-page guide](backup-guide.md) explains the choices.
11. `11-Restore-Folder.ps1` brings a department folder back, and says how long it took.
12. `12-Test-Backup.ps1` deletes a folder on purpose, brings it back from both copies and compares every file.
13. `13-Monday-Report.ps1` asks all three machines for missing updates, full disks, unused accounts and failed backups, and puts the answers on one page. See the [one-page guide](monday-guide.md).
14. `14-Install-Updates.ps1` installs the missing updates, one machine at a time. It doesn't start without a good backup.
15. `15-Test-Monday-Report.ps1` makes trouble on purpose, and checks that the report sees all of it.
16. `16-Break-Something.ps1` breaks something and only shows what a member of staff says about it. Finding the cause is up to you.
17. `17-Test-Faults.ps1` causes all five faults and repairs them again.

Script 10 takes about five minutes, script 12 six, script 15 seven and script 17 seven. In between, nothing may move on the screen for two or three minutes. The first big round of updates took about twenty.

The 80 GB are enough to build the machines. The backup disk and the saved points come on top of that: after step 6, everything together took 205 GB with six saved points.

`Start-Office.ps1` and `Stop-Office.ps1` switch everything on and off. Add `-SaveAs 'a name'` to the second one to save a point to go back to, and `Restore-Office.ps1 'a name'` to go back. `Show-Password.ps1` and `Open-Linux.ps1` let you in.

To work inside a Windows machine:

- Double-click its file, such as `C:\SmallOffice\machines\DC01\DC01.vmx`. VMware then shows its screen.
- `Show-Password.ps1 DC01` shows the account and the password. On PC01 the account is `.\kelipadmin`. The `.\` means "this PC's own".
- Type it carefully. Three wrong tries lock the account for 15 minutes, and the scripts use the same one.
- For most repairs, open PowerShell with a right-click and "Run as administrator".
- Close the window afterwards and choose "Run in Background".

The Windows trials run out after 180 days (server) and 90 days (PC). Add `-Rebuild` to a build script to start that machine again from nothing.

PC01 has no security chip (TPM), which Windows 11 normally asks for. VMware can only add one by hand and nothing here needs it, so the answer file tells the installer to carry on without it.

Passwords and keys are made on the laptop and stay in `C:\SmallOffice\private`. None of them are in this folder.
