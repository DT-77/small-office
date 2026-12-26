# Step 2 test

Run on 26 December 2026, 11:57 with `scripts\7-Test-Staff.ps1`. **All 23 answers are right.**

A made-up person starts in Sales, moves to Design and leaves. After each change they try to log on at PC01,
to look into the folder of every department and to save a file in it.

| Test Person | Log on | Management | Sales | Design | Warehouse | Finance |
|---|---|---|---|---|---|---|
| New in Sales | yes | no | yes | no | no | no |
| Moved to Design | yes | no | no | yes | no | no |
| Left | no | no | no | no | no | no |

| Rule | True? |
|---|---|
| Practice mode says what would happen, and changes nothing | yes |
| The first password only works to choose a new one | yes |
| A second run changes nothing | yes |
| A leaver keeps a locked account, and their files are still there | yes |
| Nobody else's account was touched | yes |
