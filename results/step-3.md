# Step 3 test

Run on 26 December 2026, 11:50 with `scripts\9-Test-House-Rules.ps1`. **All 17 answers are right.**

Two made-up people try to break every house rule on PC01. The test looks at what really happens there,
not at what DC01 says about it.

| Rule | What was tried | What happened | Right? |
|---|---|---|---|
| Passwords | A new password with 13 characters | refused | yes |
| Passwords | A new password with only small letters | refused | yes |
| Passwords | A new password with their own name in it | refused | yes |
| Passwords | The same password again | refused | yes |
| Passwords | A good new password with 14 characters | accepted | yes |
| Passwords | Another new password on the same day | refused | yes |
| Wrong guesses | The right password after 2 wrong guesses | let in | yes |
| Wrong guesses | The right password after 3 wrong guesses | locked | yes |
| USB storage | A stick that was already in when PC01 started | not shown | yes |
| USB storage | The same stick, pulled out and plugged in again | not shown | yes |
| Firewall | LX01 pings PC01 | an answer | yes |
| Firewall | A program on PC01 lets itself in, and PC01 tries it | an answer | yes |
| Firewall | LX01 tries the same program | no answer | yes |
| Screen lock | Nobody touches PC01 any more | locked after 5 minutes | yes |
| Old log-ons | The network cable is out, and the last person logs on | let in | yes |
| Old log-ons | The network cable is out, and the person before them logs on | kept out | yes |
| Wrong guesses | The right password again, until it works | let in after 15 minutes | yes |
