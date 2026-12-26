# House rules: a one-page guide

For whoever looks after the computers at Kelip Lighting. You change the rules file, and a script puts the rules into Group Policy on DC01. Every PC fetches them from there by itself. You never have to set a rule on a PC.

## The rules

| Rule | What staff notice |
|---|---|
| A password has at least 14 characters and three of these: capitals, small letters, digits, signs. It never expires. | Three random words and a digit are enough, such as `Kettle-ladder-moss7`. |
| A new password has to stay for a day, and the last 24 can't come back. | A second change on the same day is refused. |
| Three wrong guesses lock the account for 15 minutes. | It opens by itself. Until then the right password is refused too. |
| The screen locks after 5 minutes without mouse or keyboard. | Their work stays open behind the lock. |
| USB sticks, external drives, phones and discs are blocked. | A stick or a drive doesn't show up at all. Mice and keyboards work. |
| The firewall only answers pings from the office. | Nothing, unless a program on their PC has to be reached by others. |
| While DC01 is off, a PC only lets in the last person who used it. | Everyone else has to wait until DC01 is back. |

## 1. Change a rule

Open `rules\house-rules.psd1` in Notepad. Every rule is one line, with a note behind it. Change the number and nothing else.

| What you want | What to change |
|---|---|
| More time before the screen locks | `LockScreenAfterMinutes` |
| Allow USB storage again | `Blocked = 0` |
| Let the office reach a program on the PCs | Add a line under `LetIn`, such as `@{ DisplayName = 'Office: label printer'; Protocol = 'TCP'; LocalPort = 9100 }` |

## 2. Practise, then do it

```powershell
.\scripts\Start-Office.ps1
.\scripts\8-Set-House-Rules.ps1 -Practice
.\scripts\8-Set-House-Rules.ps1
.\scripts\9-Test-House-Rules.ps1
```

The second line only shows what would happen: `NEW`, `CHANGE`, `DROP` or `LINK` (the rules start to count for a group of PCs or accounts). The third line does it, and adds each change to `results\rules-log.csv`. If DC01 has only just started, that takes up to six minutes longer, because DC01 waits before it accepts new rules. The last one tries to break every rule on PC01. It takes about 17 minutes, and most of that is waiting. The laptop stays awake meanwhile, so leave its lid open.

## 3. Tell people

- **Passwords:** a new rule counts from the next time somebody changes their password. Nobody has to change it today.
- **Screen lock:** a new number counts from the next start of each PC.
- **Everything else:** each PC looks for new rules when it starts, and again within two hours.

## If something looks wrong

| You see | What it means |
|---|---|
| `NO  LogOn, LockScreenAfterMinutes ...` | There is a mistake on that line of the file. Nothing was changed at all. |
| A `CHANGE` or `DROP` that you did not expect | Somebody changed a rule by hand on DC01. Find out why before you put it back. |
| Somebody has to change their password twice on the same day | On DC01, open Active Directory Users and Computers, right-click their account and choose **Reset Password**. |
| Somebody is locked out and can't wait | On DC01, open Active Directory Users and Computers, find their account and tick **Unlock account** on the Account tab. |
| The same person is locked out again and again | Somebody may be guessing, or an old password is still saved somewhere. On DC01, event 4740 in the Security log names the computer. |

## Where the numbers come from

Looked up on 25 December 2026.

| Rule | The advice |
|---|---|
| 14 characters | [Microsoft](https://learn.microsoft.com/en-us/intune/intune-service/protect/security-baseline-settings-mdm-all) says 14. [NIST](https://pages.nist.gov/800-63-4/sp800-63b/authenticators) in America says 15 if there is nothing but a password, and [CSA](https://www.csa.gov.sg/our-programmes/cybersecurity-outreach/cybersecurity-campaigns/the-unseen-enemy-campaign/enable-2fa-and-use-strong-passphrases/) in Singapore says at least 12. |
| Mixed characters | Microsoft and CSA want them. NIST and the British [NCSC](https://www.ncsc.gov.uk/collection/passwords/updating-your-approach) advise against it. The rule stays on here because it also refuses a password with the person's own name in it. |
| Last 24, one day | Microsoft says both. Without the day, somebody could change their password 24 times in a row and [go back to the old one](https://learn.microsoft.com/en-us/windows/security/threat-protection/security-policy-settings/minimum-password-age). |
| Never expires | NIST, the NCSC and [Microsoft](https://techcommunity.microsoft.com/blog/microsoft-security-baselines/security-baseline-final-for-windows-10-v1903-and-windows-server-v1903/701084) have all dropped expiry. People only change the last digit. |
| 3 guesses, 15 minutes | Microsoft's newest advice for [Windows Server 2025](https://techcommunity.microsoft.com/blog/microsoft-security-baselines/windows-server-2025-security-baseline/4358733). The NCSC says 5 to 10 guesses, so that fewer people lock themselves out. |
| 5 minutes | Microsoft says 15 at most. The office chose a stricter number. Windows [also locks](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-10/security/threat-protection/security-policy-settings/interactive-logon-machine-inactivity-limit) a PC when its display goes off, so the display follows the same number. |
| USB blocked | Microsoft only stops people from saving to drives without encryption. The office chose a stricter rule, because a stick can also bring something in. It has two locks: [no access](https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-admx-removablestorage) to any storage that is plugged in, and [no start](https://learn.microsoft.com/en-us/windows/client-management/client-tools/manage-device-installation-with-group-policy) for any USB drive. The first one alone left a gap. |
| Firewall | Microsoft also lets nothing in, but on the office network it still accepts exceptions that a program makes by itself. Here they don't count. |
| Last person only | Windows remembers ten people, and Microsoft gives no number. With ten, somebody who has left could still log on with the network cable out. |
