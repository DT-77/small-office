# Staff accounts: a one-page guide

For whoever looks after the accounts at Kelip Lighting. You change the staff list, and a script makes the accounts match it. You never have to change an account by hand.

## 1. Change the list

Open `staff\staff.csv` in Excel or Notepad. There is one line for each person.

| What happened | What to change |
|---|---|
| Someone starts | Add a line with the next free number, such as K022, and no `LastDay`. |
| Someone changes jobs | Change `Department`, `JobTitle` or both. |
| Someone leaves | Fill in `LastDay`, such as 2027-01-31. Keep the line. |
| Lock someone out today | Fill in yesterday as `LastDay`. |
| Someone comes back | Empty `LastDay`. Their old account opens again, with a new password. |

In Excel, save it as **CSV UTF-8**. The departments are Management, Sales, Design, Warehouse and Finance.

## 2. Practise, then do it

```powershell
.\scripts\Start-Office.ps1
.\scripts\6-Update-Staff.ps1 -Practice
.\scripts\6-Update-Staff.ps1
```

The second line only shows what would happen: `NEW`, `MOVE`, `LOCK` or `BACK`. If you see a name you did not expect, stop and check the list. The third line does it. Each change is added to `results\staff-log.csv`, with the time and who ran the script.

## 3. Tell people

- **New starter:** `.\scripts\Show-Password.ps1 nadia.yusof` shows the first password. Give it to them in person. Windows asks for a new one at the first log-on.
- **Job change:** ask them to log off and on again. Until then they only have the old folder.
- **Leaver:** run the script on the day after their last day. It does not run by itself. If they are still logged on somewhere, restart that computer, because locking an account does not end a log-on.

## If something looks wrong

| You see | What it means |
|---|---|
| `NO  Line 5 (K004 ...)` | There is a mistake on that line of the list. Nothing was changed at all. |
| `NO  MOVE ...  failed` | Only that change went wrong. Fix the cause and run the script again. A second run never does any harm. |
| `--  ... not on this list` | Someone has an account but no line. They keep their account, in case the line was lost by accident. |
| `--  ... was locked by hand` | Someone locked this account without the list. Find out why before you unlock it. |
