# Runs inside DC01 and PC01, before any staff member has an account.

$ErrorActionPreference = 'Stop'
$office = Import-PowerShellDataFile C:\Office\office.psd1

# 1. Only admins may open C:\Office. The laptop runs its scripts from there as an admin,
#    so anyone who could change a file in it could take over the machine.
icacls.exe C:\Office /inheritance:r /grant:r 'SYSTEM:(OI)(CI)F' 'Administrators:(OI)(CI)F' | Out-Null
icacls.exe C:\Office\* /reset /T | Out-Null
'  OK  Only admins can open C:\Office'

# 2. Windows makes a password expire after 42 days. For the admin account that would stop every script.
#    A domain controller has no accounts of its own, so there this was done before it became one.
if ((Get-CimInstance Win32_ComputerSystem).DomainRole -lt 4) {
    Set-LocalUser $office.Admin -PasswordNeverExpires $true
    "  OK  The password of $($office.Admin) no longer expires"
}

# 3. A PC goes to sleep when nobody touches it for a while. VMware then switches the whole machine off.
powercfg.exe /change standby-timeout-ac 0
if ($LASTEXITCODE -ne 0) { throw 'Could not switch off sleep.' }
'  OK  It no longer goes to sleep by itself'
