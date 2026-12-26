# Step 4 test

Run on 26 December 2026, 19:16 with `scripts\12-Test-Backup.ps1`. **All 23 answers are right.**

A shared folder with 487 files (141 MB) is deleted twice and brought back, once from each copy.

| How long it took | |
|---|---|
| The backup itself | 3 minutes for the disk, 0.6 for LX01 |
| Folder back from DC01's second disk | 0:24 minutes |
| Folder back from LX01 | 1:25 minutes |

| What was tried | What happened | Right? |
|---|---|---|
| Another program has one of the files open | yes | yes |
| Both copies are made | Disk good, LX01 good | yes |
| The folder is deleted (Disk) | gone: yes | yes |
| Files after the restore from Disk | 0 missing, 0 changed, 0 extra | yes |
| Files that other people can open than before | 0 | yes |
| The shared folder on the network (Disk) | works | yes |
| Copies of the files that were left on the way (Disk) | 0 | yes |
| The folder is deleted (LX01) | gone: yes | yes |
| Files after the restore from LX01 | 0 missing, 0 changed, 0 extra | yes |
| Anyone but admins can open the folder from LX01 | no | yes |
| The shared folder on the network (LX01) | works | yes |
| Copies of the files that were left on the way (LX01) | 0 | yes |
| A copy with one wrong byte | refused | yes |
| DC01's key reads a copy on LX01 | refused | yes |
| DC01's key wipes the copies on LX01 | refused, copies untouched | yes |
| Nothing wrong | good | yes |
| There was never a backup | never made | yes |
| The last good one is 50 hours old | too old | yes |
| The last one failed | failed | yes |
| Only the copy for LX01 failed | failed | yes |
| DC01 was switched off in the middle of one | failed | yes |
| A restore that has nothing to bring back | it says so | yes |
| The test folder and the damaged copy are gone again | DC01 yes, LX01 yes | yes |

The six answers from "Nothing wrong" to "DC01 was switched off in the middle of one" use a made-up log. The rest really happened.
