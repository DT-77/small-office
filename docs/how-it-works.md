# How each part works

The longer explanation behind the [main page](../README.md).

## Staff accounts

![You change the list, practise, and then do the real run. A new starter gets an account and one folder. Someone who changes jobs gets the new folder instead of the old one. A leaver is locked out, and their files stay.](staff.svg)

The script knows people by their staff number, because names can change and two people can share one. It checks the whole list before it changes anything, never deletes an account, and only reports people who are missing from the list. Each change it makes is written to [results/staff-log.csv](../results/staff-log.csv): first the 20 accounts, then a new starter, a job change, a leaver and two corrections.

Locking an account does not end a log-on that has already started. Someone who is still logged on keeps their folders until they log off, so the guide says to restart that computer.

DC01 has two jobs, accounts and files. That is usual in an office this small. A bigger company would give each its own server.

## House rules

![You change the rules file, practise, and then set the rules. They go into Group Policy on DC01, and every PC fetches them from there.](rules.svg)

All rules are in one file, one line each. The script checks the whole file, compares it with Group Policy on DC01 and changes only what is different. So it also finds a rule that somebody changed by hand, and puts it right. Every change is written to [results/rules-log.csv](../results/rules-log.csv).

The password rules count for every account, because DC01 checks every password. The other rules count for the staff PCs.

Many programs let themselves in through the firewall when they are installed. Here that doesn't count any more, and neither do the 103 exceptions that come with Windows. A PC only answers a ping.

USB storage was tried with a stick that VMware made, with a real external drive and with a disc. A phone falls under the same rule, but that hasn't been tried.

## Backup

![Every night DC01 makes two copies. All of DC01 goes to its own second disk, and the department folders also go to LX01. DC01 can hand a copy in there, but not read, change or delete one.](backup.svg)

There are two copies because there are two kinds of bad day. A folder that somebody deleted comes back from DC01's second disk. In the latest test that took 24 seconds for 141 MB. If Windows on DC01 is broken, all of DC01 can be built again from that same disk, which took nine minutes. But if somebody has taken DC01 over, that disk can't be trusted any more. So the folders also go to another machine, through a door that only lets copies in.

Both copies are on one laptop, and neither is offline. A real office would also need one in another building. The guide lists what else is missing.

## Monday report

![The page says that two things have to be done today. LX01 is missing 59 updates and DC01 is missing 4. Below that is a list of everything that was checked and is fine.](monday-report.png)

One page says what has to be done today, what can wait until later this week, and what is fine. A machine that gives no answer is on it as a problem, because silence is not good news. Two real pages are in [results/monday](../results/monday), from before and after the updates. Before the updates 63 were missing, and afterwards none.

## Five faults

| Ticket | What somebody said |
|---|---|
| [1](../tickets/1-no-websites.md) | No website opens, but our folder works |
| [2](../tickets/2-trust-relationship.md) | I can't log on at this PC, something about a trust relationship |
| [3](../tickets/3-folder-closed.md) | I can't open the Design folder, and my colleagues can |
| [4](../tickets/4-domain-not-available.md) | Somebody restarted this PC, and now my domain isn't available |
| [5](../tickets/5-locked-again.md) | My account is locked again, ten minutes after you opened it |

The faults were made on purpose and repaired by script, so the cause was known beforehand. The tickets show how to get from the complaint to the cause, with what the machines really said. The people and their colleagues are part of the story, because there is only one staff PC here.

`16-Break-Something.ps1` is there to practise without knowing the cause. Try that before you read the tickets, because they give the answers away.
