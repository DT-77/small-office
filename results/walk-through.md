# Used like an ordinary person would

The tests all passed, but they only do what a test does. So on 26 December 2026 an AI model went through the project the way a person would: by the README and the guides, at awkward moments, and with the repair commands typed as the tickets give them. That found mistakes which no test had shown.

| What was done | What went wrong | Now |
|---|---|---|
| Deleted the Design folder and restored it while DC01 was making its backup | The restore stopped, and said that the folder "was already gone that night". Windows can only do one of the two at a time. This is likely, because DC01 catches up on a missed night some minutes after a start | It says that a backup is running, waits for it, and then restores |
| Switched the office off during a backup | The backup was cut off and nothing said so. The Monday report still called both copies good | `Stop-Office.ps1` waits for the backup |
| Cut the power of DC01 during a backup | The same silence | The Monday report says that the last backup was cut off, and when |
| Broke something straight after a start | "Everything is ready", and then an error. Windows on DC01 answered after 54 seconds, but the accounts only after 100 | Ready now means that the accounts answer too |
| Went back to a saved point with a fault still open | The next fault was refused, because the note of the old one was still there | Going back clears that note |
| Repaired fault 4 as the ticket says | The last line of the repair gave an error, although PC01 was repaired | The ticket has a better last line, which shows that PC01 found DC01 |
| Asked for a folder that doesn't exist | Fifteen lines of red text, without the reason | The message comes first and gives the reason. PowerShell still adds a few red lines of its own below it |
| Took the oldest backup from the list, which had an empty Design folder | It said that nothing came back, which is right, and to look for an older one, which didn't exist | It says to look for another one |
| Read the Monday report | "KB2267602 is missing" on two machines, without saying what that is | It says that this is Defender's list of viruses |

What went right the first time: the restore itself, older versions from the list, and the cause and repair of all five faults. A repair that was only half done was refused each time.

Each repaired part was tried again in the same situation. After that all six tests ran once more, one after another, and every answer was right: 18, 23, 17, 23 and 20, and all five faults. The files for steps 4 to 6 here are from that round.
