# Runs inside PC01. Logs on as one staff member, the way the log-on screen does, and tries every folder as them.
# Writes one line for each question, such as "Sales=yes".
param([string]$Account)

$ErrorActionPreference = 'Stop'
$office = Import-PowerShellDataFile C:\Office\office.psd1

# The passwords come in as a file. Read it and delete it. The first time there are two: the old one and the new one.
$passwords = @(Get-Content C:\Office\test-passwords.txt)
Remove-Item C:\Office\test-passwords.txt

# Windows can do both of these, but PowerShell has no command for them. This borrows them from Windows itself.
Add-Type -Namespace Office -Name Windows -MemberDefinition @'
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool LogonUser(string account, string domain, string password, int kind, int provider, out IntPtr person);
    [DllImport("netapi32.dll", CharSet = CharSet.Unicode)]
    public static extern int NetUserChangePassword(string domain, string account, string oldPassword, string newPassword);
'@
$person = [IntPtr]::Zero

# Gives 0 if the log-on worked, or else the number of the reason why not.
function Enter-Office ([string]$Password, [int]$Kind = 2, [int]$Provider = 0) {
    if ([Office.Windows]::LogonUser($Account, $office.ShortName, $Password, $Kind, $Provider, [ref]$script:person)) { 0 }
    else { [Runtime.InteropServices.Marshal]::GetLastWin32Error() }
}

# 1. The first time, Windows must refuse the first password until there is a new one (reason 1907).
if ($passwords.Count -eq 2) {
    $reason = Enter-Office $passwords[0]
    $change = [Office.Windows]::NetUserChangePassword($office.Domain, $Account, $passwords[0], $passwords[1])
    "MustChange=$(if ($reason -eq 1907 -and $change -eq 0) { 'yes' } else { "no ($reason, $change)" })"
}

# 2. Log on. The only good reason to be refused is that the account is locked (reason 1331).
$reason = Enter-Office $passwords[-1]
"LogOn=$(switch ($reason) { 0 { 'yes' } 1331 { 'no' } default { "error $reason" } })"

# Says if something may be done. 5 is "access denied" and 1331 is "account locked".
# Any other number means that the test itself went wrong.
function Test-Allowed ([scriptblock]$Do) {
    try { & $Do | Out-Null; 'yes' }
    catch {
        $reason = $_.Exception.InnerException.HResult -band 0xFFFF
        if ($reason -in 5, 1331) { 'no' } else { "error $reason" }
    }
}

# 3. Look into every folder, and save a file in it. Someone who can't log on could still try the folders
#    from somebody else's computer, with their own name and password. Kind 9 does the same.
if ($reason) { Enter-Office $passwords[-1] 9 3 | Out-Null }
$me = [Security.Principal.WindowsIdentity]::Impersonate($person)
try {
    foreach ($department in $office.Departments) {
        $look = Test-Allowed { [IO.Directory]::GetFiles("\\dc01\$department") }
        $save = Test-Allowed { [IO.File]::WriteAllText("\\dc01\$department\$Account.txt", 'Saved by the test') }
        "$department=$(if ($look -eq $save) { $look } elseif ($look -eq 'yes') { 'only looks' } else { "$look, $save" })"
    }
}
finally { $me.Undo() }

# 4. Windows gives everyone who logs on a folder in C:\Users. Take this one away again.
$sid = (New-Object Security.Principal.NTAccount $office.ShortName, $Account).Translate([Security.Principal.SecurityIdentifier])
Get-CimInstance Win32_UserProfile -Filter "SID = '$sid'" | Remove-CimInstance
