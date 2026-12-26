# Step 6 test

Run on 26 December 2026, 19:29 with `scripts\17-Test-Faults.ps1`. **All 5 faults were seen and repaired.**

The time is that of the repair alone, by script. Finding the cause is not in it.

| Fault | Before | Broken | Repaired | Time | Right? |
|---|---|---|---|---|---|
| 1 | works | broken | works | 0:04 | yes |
| 2 | works | broken | works | 1:14 | yes |
| 3 | works | broken | works | 0:08 | yes |
| 4 | works | broken | works | 0:04 | yes |
| 5 | works | broken | works | 0:06 | yes |

## What the machines said

- **Fault 1, broken:** website name: no (www.msftconnecttest.com : DNS server failure). Straight to an address on the internet: works. Office name: 10.84.20.10
- **Fault 1, repaired:** website name: 23.2.20.215. Straight to an address on the internet: works. Office name: 10.84.20.10
- **Fault 2, broken:** PC01 asks DC01 for a new ticket and is refused, because its secret is wrong. nltest: Trusted DC Connection Status Status = 0 0x0 NERR_Success
- **Fault 2, repaired:** PC01 asks DC01 for a new ticket and gets a new ticket. nltest: Trusted DC Connection Status Status = 0 0x0 NERR_Success
- **Fault 3, broken:** Groups of junjie.lim: Domain Users. The folder: Allow Administrators FullControl, Allow Design Modify, Allow SYSTEM FullControl. The share: Allow Administrators Full, Allow Design Change
- **Fault 3, repaired:** Groups of junjie.lim: Domain Users, Design. The folder: Allow Administrators FullControl, Allow Design Modify, Allow SYSTEM FullControl. The share: Allow Administrators Full, Allow Design Change
- **Fault 4, broken:** dc01.kelip.internal: no (dc01.kelip.internal : DNS name does not exist). dc01: 10.84.20.10. A log-on gets: We can't sign you in with this credential because your domain isn't available. Make sure your device is connected to your organization's network and try again. If you previously signed in on this device with another credential, you can sign in with that credential (code 1311). Website: 203.69.138.214. PC01 asks: 1.1.1.1, 1.0.0.1
- **Fault 4, repaired:** dc01.kelip.internal: 10.84.20.10. dc01: 10.84.20.10. A log-on gets: The user name or password is incorrect (code 1326). Website: 103.1.139.89. PC01 asks: 10.84.20.10
- **Fault 5, broken:** locked: True, new wrong passwords: no, watched for 0 seconds, last locked at 19:27:31 from PC01
- **Fault 5, repaired:** locked: False, new wrong passwords: no, watched for 81 seconds, last locked at 19:27:31 from PC01
