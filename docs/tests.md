# What was tested, and what went wrong

Every test, its latest result, and every fault that was found on the way. Back to the [main page](../README.md).

## Does it work?

So far, yes.

- **Step 1, the network.** On 25 December 2026 these scripts built all three machines from nothing, and all 18 answers of the test were right. The latest result is in [results/step-1.md](../results/step-1.md).
- **Step 2, the staff accounts.** The test follows a made-up person through a first day, a job change and a last day, and all 23 answers are right. The latest result is in [results/step-2.md](../results/step-2.md).
- **Step 3, the house rules.** Two made-up people try to break every rule on PC01, and all 17 answers are right. The latest result is in [results/step-3.md](../results/step-3.md).

All six tests were run once more on 26 December 2026, after the last repairs, and every answer was right: 18, 23, 17, 23 and 20, and all five faults.

- **Step 4, the backup.** A shared folder with 487 files was deleted and brought back, once from each copy. Every file was the same as before. In the latest run it took 24 seconds from DC01's second disk and a little under a minute and a half from LX01. All 23 answers are right, and six of them use a made-up log. The Design folder was also deleted once, with a restart of DC01 before the restore. All 40 files came back in 33 seconds. The backup also starts by itself: at 17:20 with DC01 on, and six minutes after the start when DC01 had been off at the set time. It was set to those times for the try-out, and nobody has waited for a real 21:00 yet. All of DC01 was also built again once on an empty disk, and [results/step-4-rebuild.md](../results/step-4-rebuild.md) compares it with before. The latest result is in [results/step-4.md](../results/step-4.md).
- **Step 5, the Monday report.** Real trouble was made on purpose: an old package on LX01, a nearly full disk on PC01, a backup disk that drops out, and an account that nobody uses. The report saw all of it. All 20 answers are right, but nine of them use made-up input, such as a machine that says nothing, and two pretend that it is 60 days later. The latest result is in [results/step-5.md](../results/step-5.md).
- **Step 6, the five faults.** Each fault was checked three times: it works before, it is broken afterwards, and it works again after the repair. All five went that way. For fault 3 the script compares Jun Jie's groups with the rights on the folder. It doesn't log on as Jun Jie. The latest result is in [results/step-6.md](../results/step-6.md).

A test is only worth something if it can also fail. So three faults were made on purpose: a folder that everyone could read, a job change that kept the old folder, and a leaver who was not locked. The test finds all three. It missed the first one until it was improved (see below).

For the house rules, nine rules were made too loose by hand on DC01. In a second round four were changed in other ways: only two guesses, an account that opens again after one minute, a screen that locks after one minute, and no answer to a ping. The test notices all of them, and running the rules script once put them right each time. At first it missed the screen lock (see below).

## What went wrong

### Used like an ordinary person would

After all tests had passed, an AI model used the office the way a person would, at awkward moments. That found nine more mistakes. The two that matter most: a restore failed while a backup was running, and switching the office off cut a backup short without a word. The [walk-through](../results/walk-through.md) lists all nine and what was done about them.

### Step 1

- **LX01 worked the first time and had no network the second time.** Ubuntu was giving its network cards new names while one of them was already in use, and it did not always win. Building the machine more than once is what showed it. The cards now keep the names they start with.
- **The right password was refused, twice.** Windows PowerShell can put a hidden mark in front of the text it hands to another program, so LX01 had been given a slightly different password. The first repair only worked in some windows, and that came out in step 2. The scripts now start with an empty line, which catches the mark.
- **The office could reach the home router.** The first firewall let the office out to everything. LX01 now blocks private addresses, and the test checks that. Switching the rule off for a moment let the home router answer again, so it really is that rule doing the work.
- **Windows left the admin password where anyone could read it.** The installer keeps a copy of its answer file, `unattend-original.xml`, and every user of that machine could open it. A check after the first build of DC01 found it. The first-start script now deletes it. Each machine also has its own password, so one leak would not open the others.

### Step 2

- **The test missed an open folder.** The Finance folder was opened to everyone on purpose, to see if the test would notice. It still said that all was right, because it only tried to save files and never to look at them. It now does both.
- **Every new account failed the first time.** VMware puts quotation marks around a command, and the last one reached the staff script as the name of its password file. The accounts were only half made. They start out locked, so nobody could have used them, and the next run finished them.
- **A correction would have been missed.** In the first real run one name was typed in capitals. That showed that the script did not look at capitals when it compared the list with the accounts, so a corrected name would have stayed as it was. It now sees the difference.
- **DC01 refused its own admin.** Between becoming the domain controller and restarting, it did not accept `kelipadmin`, so the script could not fetch its answers. It does accept `.\kelipadmin`, which means this machine's own account.
- **Staff could have taken over PC01.** The laptop runs its scripts from `C:\Office` as an admin, and everyone who could log on to that PC could change them. Nobody had an account yet. Now only admins can open that folder.
- **Every script would have stopped on 5 February 2027.** Windows makes a password expire after 42 days, and that included the admin's. The scripts now switch that off for this one account.
- **PC01 switched itself off.** With nobody at the keyboard it went to sleep after a quarter of an hour, and VMware then turned it off. It now stays awake.
- **The laptop crashed halfway.** A fault in its graphics driver cut everything off while DC01 was becoming the domain controller. DC01 and PC01 have to agree about each other, so `Restore-Office.ps1` always takes all three machines back to the same saved point.

### Step 3

- **A USB stick stayed open.** With the rule switched on, the first full run of the test could still open a file on a stick and save one. Windows takes its usual rule off at every start, and only sets it again when somebody logs on. If a program is using the stick at that moment, it stays open. A log that Windows keeps for itself showed that. A second rule now stops Windows from starting a USB drive at all.
- **The screen lock was only right by luck.** With the rule set to 15 minutes by hand, PC01 still locked after 5. Windows also locks a PC when its display goes off, and that happens after 5 minutes by itself. So the test had never shown that the rule works, and a longer time in the rules file would not have counted. The display now follows the same number.
- **Windows said that the rules had arrived, and they had not.** DC01 refuses new password rules in the first six minutes after it starts, and the command that fetches them reports success all the same. The event log is honest. The script now reads that log and waits.
- **"Changes made: 21", and nothing had changed.** A column in the script was called `Set`, a word that already means something else in PowerShell, so the script went past every change without a sound. A try-out with stand-ins showed it before it ran on DC01. The last line now counts what was really done.
- **The test could have touched a real drive.** During a try-out by hand, a real external drive was still connected to PC01. The USB rule kept PC01 out of it. But the test switches every USB drive off and on, and with the rule off it would even have saved a file on a real stick. It now stops when a real drive is plugged in, or when PC01 is still open in a VMware window.

### Step 4

- **The first backup counted files for six minutes and copied none.** Windows was asked for a "system state" backup, which looks at every system file one by one. A backup of the whole disk goes block by block and takes two to three minutes. It can also rebuild all of DC01, and a system state backup can't do that on an empty disk.
- **DC01 didn't use its own key.** The account that made the key file had kept a right to it, and SSH ignores a key that others can read. So LX01 never got to see it. The key now belongs to the system and the admins only.
- **The backup was good and the log said "failed".** The line that writes down how much room is left had a mistake in it. The Monday report was tried for the first time a minute later, and this was the first thing it found.
- **A restore said "is back", and nothing had come back.** If somebody empties a folder and nobody notices until the next day, the newest backup holds an empty folder. The script now says when nothing came back, and to look for an older backup.
- **A copy of the files stayed behind on DC01.** A restore from LX01 unpacks everything into a folder of its own first. A file with a very long name couldn't be deleted there afterwards, and the script kept quiet about it. The next restore stumbled over it. The test now has a file with a name that long, and checks that nothing stays behind.
- **Repairing the backup could have handed over LX01.** The set-up script put the text of DC01's key into a script that runs as root on LX01, without looking at it. Somebody who had taken over DC01 could have put a command in there. A check of the scripts found it before it was ever used that way. The script now only accepts text that is really a key.
- **LX01 would have filled up and stayed full.** It only threw old copies away after a new one had come in. With a full disk nothing could come in, so nothing would ever have been thrown away. It now tidies up first, and always keeps the last seven.
- **The rebuilt DC01 didn't know PC01 any more.** Everything on DC01 was back as it was, and still nobody new could have logged on at PC01. PC01 had got a new secret after that backup was made. So a restore isn't finished when the server is back. The guide now has a list of what to look at afterwards.
- **A damaged backup disk would have been wiped.** The guide says to run the set-up again when a backup fails. A disk that Windows can't read any more looks just as empty as a new one, and the script formatted that without asking. A check of the scripts found it. If there were ever good backups on the disk, it now stops and leaves the disk alone.

### Step 5

- **The report could have said "none missing" for ever.** When Ubuntu can't reach the internet, its update command still reports success. LX01 would have looked perfect every Monday. The command is now told to count that as an error.
- **The report believed the backup log.** The log says how it went that night. If the backup disk dropped out the next morning, the page would still have said "good". DC01 now checks that the disk is there.
- **DC01 restarted twice.** After the big security update it came back, and half a minute later Windows restarted it once more to finish. The update script had already asked its next question by then and waited for an answer that never came. It now waits until a machine has stayed on for two minutes.

### Step 6

- **The tools said that everything was fine, and nobody could log on.** For fault 2, DC01 gets a new secret for PC01. `nltest` and `Test-ComputerSecureChannel` both went on saying that the two trust each other, because the old connection was still open. A real log-on got the "trust relationship" message at once. The check now throws PC01's tickets away and lets it ask for a new one, and only then does DC01 look at the secret.
- **The first complaint for fault 4 was not true.** It said that the office folders didn't open. With a public name server they still did, because Windows also asks around on the local network for the short name `dc01`. Logging on went on working too, until PC01 restarted. So now the script restarts PC01, and the complaint is about logging on.
- **PC01 hung for ten minutes, but only in the full test.** Tried one by one, six restarts with the wrong name server were fine. The difference was fault 2 just before it: PC01 had joined the domain again, and then its next start had no DC01. With one more normal start after the repair, it did not happen again. What Windows waits for there is still unclear.
- **An unsolved fault would have counted as solved.** For fault 5, a task keeps trying a wrong password. It first tried to open a shared folder, and DC01 only counted one try a minute, so after an unlock it took more than two minutes to lock again. The check only watched for 80 seconds. The task now asks DC01 for the staff names instead, and locks the account within a minute.
- **Bad repairs counted as good ones.** The first checks only asked whether the complaint was over. Opening the Design folder for the whole company would have passed, and so would switching the lock-out off for everybody. The checks now also look at how things are set. Six of these bad repairs were tried, and all six are refused.
