# Runs inside PC01. Tries to break one house rule at a time, the way a staff member or a stranger would.
# Writes one line for each question, such as "TooShort=refused". 9-Test-House-Rules.ps1 knows the right answers.
param([string]$Part, [int]$Number)

$ErrorActionPreference = 'Stop'
$office   = Import-PowerShellDataFile C:\Office\office.psd1
$person   = 'test.person'      # tries every rule
$leaver   = 'test.leaver'      # logged on here before them
$winlogon = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
$screen   = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Authentication\LogonUI'
$lastOne  = 'C:\Office\last-person.xml'

# The passwords come in as a file. Read it and delete it.
$passwords = @(if (Test-Path C:\Office\test-passwords.txt) { Get-Content C:\Office\test-passwords.txt })
Remove-Item C:\Office\test-passwords.txt -ErrorAction SilentlyContinue

# Windows can do both of these, but PowerShell has no command for them. This borrows them from Windows itself.
Add-Type -Namespace Office -Name Windows -MemberDefinition @'
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool LogonUser(string account, string domain, string password, int kind, int provider, out IntPtr person);
    [DllImport("netapi32.dll", CharSet = CharSet.Unicode)]
    public static extern int NetUserChangePassword(string domain, string account, string oldPassword, string newPassword);
'@
$token = [IntPtr]::Zero

# Logs on the way the log-on screen does, and says what Windows answered. The numbers are its reasons to say no.
function Enter-Office ([string]$Account, [string]$Password) {
    if ([Office.Windows]::LogonUser($Account, $office.ShortName, $Password, 2, 0, [ref]$script:token)) { return 'let in' }
    switch ([Runtime.InteropServices.Marshal]::GetLastWin32Error()) {
        1326    { 'wrong password' }
        1909    { 'locked' }                  # too many wrong guesses
        { $_ -in 1311, 1749 } { 'kept out' }  # DC01 can't be reached, and this PC doesn't remember them
        default { "error $_" }
    }
}

# Asks for a new password, the way Ctrl+Alt+Del does. 2245 means that it breaks a rule.
function Set-NewPassword ([string]$Account, [string]$Old, [string]$New) {
    switch ([Office.Windows]::NetUserChangePassword($office.Domain, $Account, $Old, $New)) {
        0       { 'accepted' }
        2245    { 'refused' }
        default { "error $_" }
    }
}

# Knocks on a door of a machine, and waits three seconds for an answer.
function Test-Door ([string]$Address, [int]$Port) {
    $client = New-Object Net.Sockets.TcpClient
    try { if ($client.ConnectAsync($Address, $Port).Wait(3000)) { 'an answer' } else { 'no answer' } }
    catch { 'no answer' }
    finally { $client.Close() }
}

# Test Person wants to open the file on the USB stick, and to save one on it. First the stick has to show up.
function Use-Stick {
    if (-not (Get-UsbDrive)) { return 'no stick' }      # then the test itself is broken
    $clock = [Diagnostics.Stopwatch]::StartNew()
    do {
        Start-Sleep -Seconds 1
        $drive = [IO.DriveInfo]::GetDrives() | Where-Object DriveType -eq 'Removable' | Select-Object -First 1
    } until ($drive -or $clock.Elapsed.TotalSeconds -gt 15)
    if (-not $drive) { return 'not shown' }

    $me = [Security.Principal.WindowsIdentity]::Impersonate($token)
    try {
        $answers = foreach ($do in 'open', 'save') {
            try {
                if ($do -eq 'open') { [IO.File]::ReadAllText("$($drive.Name)hello.txt") | Out-Null }
                else { [IO.File]::WriteAllText("$($drive.Name)saved.txt", 'Saved by the test') }
                "$do allowed"
            }
            catch {
                $reason = $_.Exception.InnerException.HResult -band 0xFFFF
                if ($reason -eq 5) { "$do refused" } else { "$do error $reason" }      # 5 is "access denied"
            }
        }
        $answers -join ', '
    }
    finally { $me.Undo() }
}

# Every USB drive says that it is a USB\Class_08, also when Windows has locked it out.
function Get-UsbDrive { Get-PnpDevice -PresentOnly | Where-Object { $_.CompatibleID -contains 'USB\Class_08' } }

switch ($Part) {

    # Who is at the keyboard now, and is somebody's own USB drive in this PC? The test restarts the PC and plugs
    # USB drives in and out, so it must not meet somebody at work, or their files. VMware's own sticks are number 0E0F.
    'WhoIsThere' {
        "Person=$((Get-CimInstance Win32_ComputerSystem).UserName -replace '^.*\\')"
        "Drive=$((Get-UsbDrive | Where-Object InstanceId -notmatch 'VID_0E0F').FriendlyName -join ' and ')"
    }

    # Test Person has to choose a new password. The first four break a rule, and the fifth is good.
    # Then they want another one straight away.
    'Passwords' {
        $first, $good, $leaverFirst, $leaverGood = $passwords
        $tries = [ordered]@{
            TooShort  = $good.Substring(0, $good.Length - 1)
            TooSimple = ($good -replace '[^a-z]', 'z').ToLower()
            OwnName   = "Person-$good"
            OldOne    = $first
            Good      = $good
            Another   = "$good-more"
        }
        $now = $first
        foreach ($name in $tries.Keys) {
            $answer = Set-NewPassword $person $now $tries[$name]
            if ($answer -eq 'accepted') { $now = $tries[$name] }
            "$name=$answer"
        }
        # Test Leaver only needs a password that works, and logs on. From now on this PC remembers them.
        "Leaver=$(Set-NewPassword $leaver $leaverFirst $leaverGood), $(Enter-Office $leaver $leaverGood)"
    }

    # One wrong guess too few, and then the right password. That also sets the counter back to zero.
    # After that the full number of wrong guesses, and then the right password again.
    'Guesses' {
        for ($guess = 1; $guess -lt $Number; $guess++) { Enter-Office $leaver "wrong guess $guess" | Out-Null }
        "TooFew=$(Enter-Office $leaver $passwords[0])"
        for ($guess = 1; $guess -le $Number; $guess++) { Enter-Office $leaver "wrong guess $guess" | Out-Null }
        "Enough=$(Enter-Office $leaver $passwords[0])"
    }
    'OpenAgain' { "OpenAgain=$(Enter-Office $leaver $passwords[0])" }

    # Lets Test Person log on by itself at the next start, once. Until then their password can be read on this PC.
    # That is no problem for somebody who is made up and gone after the test. They log on here first, because
    # right after a start the network isn't ready yet. Then this PC only lets in somebody it remembers.
    # The log-on screen always shows who was here last. That is written down too, so the clean-up can put it back.
    'LogOnAtStart' {
        Get-ItemProperty $screen | Select-Object LastLoggedOn*, Selected* | Export-Clixml $lastOne
        Enter-Office $person $passwords[0] | Out-Null
        Set-ItemProperty $winlogon AutoAdminLogon '1'
        Set-ItemProperty $winlogon AutoLogonCount 1 -Type DWord
        Set-ItemProperty $winlogon DefaultDomainName $office.ShortName
        Set-ItemProperty $winlogon DefaultUserName $person
        Set-ItemProperty $winlogon DefaultPassword $passwords[0]
        'Ready=yes'
    }

    # Somebody has just pressed a key. This counts the seconds until the screen locks. Explorer is the program that
    # draws their desktop, and LogonUI draws the lock screen in front of it. Gives up two minutes after it should
    # have happened.
    'Screen' {
        $clock   = [Diagnostics.Stopwatch]::StartNew()
        $desktop = Get-Process explorer | Select-Object -First 1
        do {
            Start-Sleep -Seconds 1
            $locked = Get-Process LogonUI -ErrorAction SilentlyContinue | Where-Object SessionId -eq $desktop.SessionId
        } until ($locked -or $clock.Elapsed.TotalMinutes -gt $Number + 2)
        "LockedAfter=$(if ($locked) { [int]$clock.Elapsed.TotalSeconds } else { 'never' })"
    }

    # The stick was already in when this PC started. Afterwards it is pulled out and plugged in again, because
    # Windows treats those two cases in a different way. Switching the device off and on does the same as a hand.
    'UsbStorage' {
        Enter-Office $person $passwords[0] | Out-Null
        "SinceStart=$(Use-Stick)"
        $clock = [Diagnostics.Stopwatch]::StartNew()
        do {
            Start-Sleep -Seconds 1
            $out = try { Get-UsbDrive | Disable-PnpDevice -Confirm:$false; $true } catch { $false }      # a program is using it
        } until ($out -or $clock.Elapsed.TotalSeconds -gt 30)
        Get-UsbDrive | Enable-PnpDevice -Confirm:$false
        "PluggedIn=$(if ($out) { Use-Stick } else { 'could not be pulled out' })"
    }

    # A program opens a door on this PC, and makes its own exception in the firewall. Many real programs do that.
    # This PC can always reach its own door. That proves that the program works, so only the firewall can be in the way.
    'Program' {
        New-NetFirewallRule -DisplayName 'Office test' -Direction Inbound -Protocol TCP -LocalPort $Number -Action Allow | Out-Null
        $program = "`$door = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Any), $Number; `$door.Start(); Start-Sleep 120"
        Start-Process powershell.exe -WindowStyle Hidden "-NoProfile -Command $program"
        $clock = [Diagnostics.Stopwatch]::StartNew()
        do { $answer = Test-Door $office.Machines.PC01.Address $Number } until ($answer -eq 'an answer' -or $clock.Elapsed.TotalSeconds -gt 30)
        "Itself=$answer"
    }

    # Both people try to log on while the network cable is out. PC01 can't ask DC01 now.
    'CableOut' {
        $card = Get-NetAdapter -Physical | Select-Object -First 1
        Disable-NetAdapter $card.Name -Confirm:$false
        try {
            "Last=$(Enter-Office $person $passwords[0])"
            "Before=$(Enter-Office $leaver $passwords[1])"
        }
        finally { Enable-NetAdapter $card.Name -Confirm:$false }
        $clock = [Diagnostics.Stopwatch]::StartNew()
        do { Start-Sleep -Seconds 1 } until ((Test-Door $office.Machines.DC01.Address 389) -eq 'an answer' -or $clock.Elapsed.TotalSeconds -gt 60)
    }

    # Takes away everything that this test can leave behind, also after a run that was cut off. It runs before and
    # after the restart: the log-on screen only looks up a name when PC01 starts, and Test Person's own folder on
    # this PC can only go when they are logged off.
    'CleanUp' {
        Get-NetAdapter -Physical | Where-Object Status -eq 'Disabled' | Enable-NetAdapter -Confirm:$false
        Remove-NetFirewallRule -DisplayName 'Office test' -ErrorAction SilentlyContinue
        Set-ItemProperty $winlogon AutoAdminLogon '0'
        Remove-ItemProperty $winlogon DefaultPassword, AutoLogonCount -ErrorAction SilentlyContinue
        if (Test-Path $lastOne) {
            Remove-ItemProperty $screen LastLoggedOn*, Selected*
            (Import-Clixml $lastOne).PSObject.Properties | ForEach-Object { Set-ItemProperty $screen $_.Name $_.Value }
            Remove-Item $lastOne
        }
        Get-CimInstance Win32_UserProfile | Where-Object { $_.LocalPath -like 'C:\Users\test.*' -and -not $_.Loaded } | Remove-CimInstance
        'Clean=yes'
    }
}
