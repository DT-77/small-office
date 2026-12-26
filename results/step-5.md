# Step 5 test

Run on 26 December 2026, 19:22 with `scripts\15-Test-Monday-Report.ps1`. **All 20 answers are right.**

"now" means today, "soon" means this week, and "fine" means that there is nothing to do.

"real" was asked from the machines. "made up" is an answer that the report was given, to see what it makes of it.

| What was tried | How | What the report said | Right? |
|---|---|---|---|
| All three machines answer, and every question is answered | real | 0 problems | yes |
| PC01's disk before | real | fine | yes |
| The backup before | real | fine | yes |
| One old package on LX01, without a security update | real | 1 more missing, now | yes |
| PC01's disk is nearly full | real | now | yes |
| The copy on the lost disk | real | now | yes |
| The copy on LX01 is made all the same | real | fine, and new | yes |
| A new account that nobody has used yet | real | fine | yes |
| The same account 60 days later | real, pretending that it is 60 days later | in the report | yes |
| A locked account 60 days later | real, pretending that it is 60 days later | left out | yes |
| A machine that says nothing | made up | now | yes |
| A security update from 20 days ago | made up | now | yes |
| A driver that nobody has to install | made up | fine | yes |
| Windows Update gives no answer | made up | now, updates: nothing | yes |
| LX01 got its last copy 50 hours ago | made up | now | yes |
| LX01 has no copy at all | made up | now | yes |
| Updates that wait for a restart | made up | now | yes |
| A trial that ends in 12 days | made up | soon | yes |
| A name with code in it runs on the page | made up | no | yes |
| Everything is back, and a new backup is made | real | DC01 yes, LX01 yes, PC01 yes, backup good | yes |
