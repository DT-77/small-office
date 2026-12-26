# Small office

The IT of a made-up company with 20 staff, built with scripts and run like a real office: accounts, security rules, backups, updates and support tickets. Everything runs on one laptop, in three virtual machines.

![The internet connects to LX01, the only way in or out of the office network. DC01 and PC01 are inside that network.](docs/network.svg)

| Machine | Job | System |
|---|---|---|
| LX01 | Router and firewall | Ubuntu Server 26.04 |
| DC01 | Staff accounts (Active Directory), office names (DNS) and shared files | Windows Server 2025 |
| PC01 | A staff member's computer | Windows 11 Enterprise |

**What is used:** PowerShell, Bash, Active Directory, Group Policy, DNS, nftables, Windows Server Backup, SSH and VMware Workstation.

## The results in short

| Question | Answer | Proof |
|---|---|---|
| Can each machine reach what it should, and nothing else? | 18 of 18 checks right | [Step 1](results/step-1.md) |
| Does everyone get their own department's folder, and only that one? | 23 of 23 | [Step 2](results/step-2.md) |
| Do the security rules hold when somebody tries to break them? | 17 of 17 | [Step 3](results/step-3.md) |
| Do deleted files really come back? | 23 of 23. 487 files in 24 seconds, all the same as before | [Step 4](results/step-4.md) |
| Can the whole server be rebuilt from its backup? | Yes, tried once: nine minutes on an empty disk | [Rebuild](results/step-4-rebuild.md) |
| Does the weekly report notice trouble? | 20 of 20 | [Step 5](results/step-5.md) |
| Can common faults be found and repaired? | 5 of 5 | [Step 6](results/step-6.md) |

Some checks use made-up input, such as a backup log from two days ago. The result pages say which ones.

## The workflow

Each step needs the one before it. There is no point in accounts without a network, or in updates without a backup to go back to.

```mermaid
flowchart LR
  A[1. Network] --> B[2. Staff accounts] --> C[3. Security rules] --> D[4. Backup] --> E[5. Weekly report and updates] --> F[6. Support tickets]
```

Changes to accounts and rules are always made the same way: **change a list, practise, do it, test it.** Practice mode shows what would happen and changes nothing. So a mistake is seen before it reaches anybody.

### 1. Build the network

Scripts build all three machines from nothing. The office can reach the internet only through LX01.

**Why:** one way in and out means one place to protect. LX01 also keeps the office away from the home network that the laptop is on.

### 2. Give people the right access

The staff list is one file. A script compares it with the accounts, and handles new starters, job changes and leavers.

**Why:** access belongs to the department and not to the person. Somebody who changes jobs gets the new folder and loses the old one in the same run. A leaver is locked and never deleted, so their files stay.

![The staff accounts in Active Directory on DC01](docs/screenshots/accounts.png)

What Priya from Sales sees when she tries to open the Design folder:

![Windows says: You do not have permission to access \\dc01\Design](docs/screenshots/closed-folder.png)

### 3. Set the security rules

Passwords, screen lock, USB storage and the firewall are set in one file and reach every PC through Group Policy.

**Why:** a rule that is set by hand on each PC is forgotten on one of them. The [rules guide](docs/rules-guide.md) gives the source for each number, such as Microsoft, NIST or CSA Singapore, and says where the office chose differently.

![Group Policy report: at least 14 characters, the last 24 passwords refused, locked for 15 minutes after 3 wrong guesses](docs/screenshots/password-rules.png)

### 4. Back up, and prove it

DC01 makes two copies every night: all of itself on a second disk, and the department folders on LX01.

**Why two:** a deleted folder and a hacked server are different problems. The disk is quick, but whoever takes over DC01 can wipe it. LX01 only lets DC01 hand copies in, not read, change or delete them.

![Every night DC01 makes two copies. All of DC01 goes to its own second disk, and the department folders also go to LX01.](docs/backup.svg)

### 5. Look after it every week

One command asks all three machines about updates, disks, unused accounts and backups. The page starts with what has to be done today. Updates only start after a good backup, one machine at a time.

**Why:** a machine that gives no answer is shown as a problem. Silence is not good news.

![The page says that two things have to be done today. LX01 is missing 59 updates and DC01 is missing 4.](docs/monday-report.png)

### 6. Solve tickets

A script breaks something and only shows the complaint. Each ticket goes from what the person said to the cause, the repair, what to tell them, and how to stop it from coming back.

| Ticket | What somebody said | Cause |
|---|---|---|
| [1](tickets/1-no-websites.md) | No website opens, but our folder works | One wrong digit in a DNS address on DC01 |
| [2](tickets/2-trust-relationship.md) | I can't log on, something about a trust relationship | PC01 and DC01 no longer share the same secret |
| [3](tickets/3-folder-closed.md) | I can't open the Design folder, and my colleagues can | Taken out of the group by hand |
| [4](tickets/4-domain-not-available.md) | My domain isn't available | The PC asks a public DNS server |
| [5](tickets/5-locked-again.md) | My account is locked again | A forgotten task with a wrong password |

Ticket 2 on the screen of PC01. Two Windows tools still said that everything was fine:

![The trust relationship between this workstation and the primary domain failed](docs/screenshots/trust-message.png)

**Why:** the complaint can also end in a bad way. Opening the Design folder to everybody would make ticket 3 go away. So the check also looks at whether things are set as they should be. Six bad repairs were tried, and all six were refused.

## What went wrong

Testing found real faults in the scripts. Five examples:

- **A test that could not fail.** The Finance folder was opened to everyone on purpose, and the test still said that all was right. It only tried to save files and never to read them. Now it does both.
- **A USB stick stayed open** although the Windows rule against it was on. A second rule closes the gap.
- **A restore said "is back", and nothing had come back,** because the newest backup held an empty folder. The script now says so.
- **The report could have said "no updates missing" for ever.** Ubuntu's update command reports success even without internet. It now counts as an error.

- **All tests passed, and real use still found nine mistakes.** Restoring a folder failed while a backup was running, and switching the office off cut a backup short without a word. Both now wait. The [walk-through](results/walk-through.md) lists all nine.

All of them are in [What was tested, and what went wrong](docs/tests.md).

## What this doesn't show

- It is a practice office on one laptop. No real people work in it, and there is one staff PC.
- Both backups are on the same laptop. A real office also needs a copy in another building and one that is offline.
- DC01 holds both accounts and files, and there is no second one. A bigger company would separate them.
- If a backup fails, nobody hears about it until the next weekly report.
- The nightly backup was seen starting by itself, but at other times than 21:00.
- All three machines were last built from nothing on 25 December 2026. Some of the scripts had small changes after that.
- The rebuild of DC01 was done once, on a virtual disk of the same size.

## Find your way

| | |
|---|---|
| [How to run it](docs/how-to-run.md) | What you need, and the scripts in order |
| [How each part works](docs/how-it-works.md) | The longer explanation |
| Guides for the person in charge | [Staff](docs/staff-guide.md), [rules](docs/rules-guide.md), [backup](docs/backup-guide.md), [weekly report](docs/monday-guide.md) |
| [`office.psd1`](office.psd1) | Every name, address and size in one place |

The virtual machines are not included. They are too big for GitHub, contain trial copies of Windows that may not be passed on, and hold passwords. The scripts build them again, with new passwords. No passwords or keys are in this repository.

All people and the company are made up. An AI model helped to write the scripts. It also built and tested steps 4 to 6 and wrote the guides and tickets for them.
