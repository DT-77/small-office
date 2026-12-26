#Requires -Version 5.1

<#
.SYNOPSIS
    Proves that the house rules really count on PC01.
.DESCRIPTION
    Tries to break every rule, the way a staff member or a stranger would, and writes down what happens:
      Passwords      Test Person tries new passwords that are too short, too simple, too personal or used before
      Wrong guesses  somebody guesses the password of Test Leaver until the account is locked. Later the test
                     waits until it opens again
      Screen lock    Test Person logs on at PC01, and then nobody touches it any more
      USB storage    Test Person tries to open a file on a USB stick, and to save one on it
      Firewall       a program on PC01 opens a door for itself, and LX01 tries to get in
      Old log-ons    both people try to log on at PC01 while the network cable is out
    The numbers come from rules\house-rules.psd1, so the test always checks what is written there.
    The answers are shown as a table and saved in results\step-3.md. If any answer is wrong, the
    script ends with an error.
    PC01 restarts twice, so nobody can be logged on there, and no real USB drive may be plugged in. The
    test makes its own two people and its own USB stick, and takes them away at the end. It takes about
    17 minutes, and most of that is waiting. The laptop stays awake meanwhile, as long as its lid is open.
.EXAMPLE
    .\scripts\9-Test-House-Rules.ps1
#>
[CmdletBinding()]
param()

. "$PSScriptRoot\lib\Office.ps1"
$office  = Get-Office
$house   = Import-PowerShellDataFile (Join-Path $office.Repo 'rules\house-rules.psd1')
$length  = $house.Passwords.MinimumLength
$guesses = $house.Passwords.WrongGuesses
$locked  = $house.Passwords.LockedMinutes
$minutes = $house.LogOn.LockScreenAfterMinutes
$pc01    = $office.Machines.PC01.Address
$door    = 8765                                                # the one that the program on PC01 opens
$stick   = Join-Path $office.MachinesPath 'stick.vmdk'
$people  = @{ 'test.person' = 'T001'; 'test.leaver' = 'T002' }

# ---- Small jobs that come back -------------------------------------------------

# Runs one part of the test inside PC01 and brings back its answers.
function Invoke-Part ([string]$Part, [string[]]$Passwords, [int]$Number) {
    if ($Passwords) {
        $file = Join-Path $office.PrivatePath 'test-passwords.txt'
        $Passwords | Set-Content -Encoding ascii $file
        Copy-ToWindows PC01 $file 'C:\Office\test-passwords.txt'
        Remove-Item $file
    }
    (Invoke-OnWindows PC01 (Join-Path $office.Repo 'tests\rules-on-pc01.ps1') $Part, $Number) -join "`n" | ConvertFrom-StringData
}

# Switches PC01 off and on again, with the USB stick in it or without.
function Restart-PC01 ([switch]$WithStick) {
    Invoke-VMrun stop PC01 soft | Out-Null
    $file  = Get-MachineFile PC01
    $parts = @(Get-Content $file) -notmatch '^ehci:0\.'
    if ($WithStick) { $parts += 'ehci:0.present = "TRUE"', 'ehci:0.deviceType = "disk"', "ehci:0.fileName = `"$stick`"" }
    $parts | Out-File -Encoding ascii $file
    Invoke-VMrun start PC01 nogui | Out-Null
    Wait-Until 'PC01 restarted' 10 { Test-WindowsReady PC01 }
}

# Takes the two people away again, with everything they left on PC01 and DC01.
function Remove-TestPeople {
    Invoke-Part CleanUp | Out-Null
    foreach ($account in $people.Keys) {
        Invoke-OnWindows DC01 (Join-Path $office.Repo 'tests\staff-on-dc01.ps1') $people[$account], '-CleanUp' | Out-Null
        Remove-Item (Join-Path $office.PrivatePath "$account-password.xml") -ErrorAction SilentlyContinue
    }
}

# Makes a password that is exactly as long as the shortest one allowed.
function New-ShortestPassword {
    do { $password = (New-RandomPassword).Substring(0, $length) }
    until ($password -cmatch '[a-z]' -and $password -cmatch '[A-Z]' -and $password -match '\d')
    $password
}

# Shows one answer, and keeps it for the table in the results.
$table = @()
$wrong = 0
function Add-Answer ([string]$Rule, [string]$Tried, [string]$Answer, [string]$Right) {
    $good = $Answer -eq $Right
    if ($good) { Write-Good "${Tried}: $Answer" } else { Write-Bad "${Tried}: $Answer. It should be: $Right"; $script:wrong++ }
    $script:table += "| $Rule | $Tried | $Answer | $(if ($good) { 'yes' } else { '**no**' }) |"
}

# The account of Test Leaver is locked after the wrong guesses. Tries the right password until it works.
function Test-OpenAgain {
    Write-Step 'Wrong guesses: does the account open again?'
    Write-Note "Locked at $($lockedAt.ToString('HH:mm')), for $locked minutes."
    do {
        Start-Sleep -Seconds 5
        $answer = (Invoke-Part OpenAgain $leaver).OpenAgain
        $after  = ((Get-Date) - $lockedAt).TotalMinutes
    } until ($answer -ne 'locked' -or $after -gt $locked + 2)
    $right  = "let in after $locked minutes"
    $answer = if ([math]::Abs($after - $locked) -le 0.5) { $answer + " after $locked minutes" } else { "$answer after $([math]::Round($after, 1)) minutes" }
    Add-Answer 'Wrong guesses' 'The right password again, until it works' $answer $right
}

# ---- Getting ready -------------------------------------------------------------

Write-Step 'Is everything on?'
foreach ($name in 'LX01', 'DC01', 'PC01') {
    if (-not (Test-MachineRunning $name)) { throw "$name is off. Run .\scripts\Start-Office.ps1 first." }
    Wait-Until "$name is ready" 5 { if ($name -eq 'LX01') { Test-LinuxReady } else { Test-WindowsReady $name } }
}
if (Test-WindowOpen PC01) { throw 'PC01 is open in a VMware window, and this test changes what is plugged in. Close the window first and choose Run in Background.' }
$found = Invoke-Part WhoIsThere
if ($found.Person) { throw "$($found.Person) is logged on at PC01, and this test restarts it. Log them off first." }
if ($found.Drive) { throw "A USB drive is plugged into PC01 ($($found.Drive)), and this test must not touch it. Take it out first." }

Write-Step 'Getting ready'
Remove-TestPeople      # an earlier test that was cut off can leave them behind
Invoke-OnLinuxAsRoot ([IO.File]::ReadAllText((Join-Path $office.Repo 'tests\make-stick.sh')))
Copy-FromLinux '/tmp/stick.img' ($stick -replace '\.vmdk$', '-flat.vmdk')
@(
    '# Disk DescriptorFile', 'version=1', 'CID=fffffffe', 'parentCID=ffffffff', 'createType="monolithicFlat"'
    "RW $((Get-Item ($stick -replace '\.vmdk$', '-flat.vmdk')).Length / 512) FLAT `"stick-flat.vmdk`" 0"
) | Out-File -Encoding ascii $stick
Write-Good 'LX01 made a USB stick with one file on it'

$list = Join-Path $env:TEMP 'test-staff.csv'
@(
    'Number,FirstName,LastName,JobTitle,Department,LastDay'
    'T001,Test,Person,Sales Executive,Sales,'
    'T002,Test,Leaver,Sales Executive,Sales,'
) | Set-Content -Encoding ascii $list
$person = New-ShortestPassword      # the passwords that the two choose for themselves
$leaver = New-ShortestPassword

try {
    Set-StayAwake $true
    Invoke-StaffScript $list -LogFile 'C:\Office\test-log.csv' | Out-Null
    Write-Good 'DC01 made an account for Test Person and Test Leaver'

    # ---- Passwords and wrong guesses --------------------------------------------

    Write-Step 'Passwords'
    $said   = Invoke-Part Passwords (Get-MachinePassword 'test.person'), $person, (Get-MachinePassword 'test.leaver'), $leaver
    $simple = if ($house.Passwords.MixedCharacters) { 'refused' } else { 'accepted' }
    $old    = if ($house.Passwords.OldOnesRefused) { 'refused' } else { 'accepted' }
    Add-Answer 'Passwords' "A new password with $($length - 1) characters" $said.TooShort 'refused'
    Add-Answer 'Passwords' 'A new password with only small letters' $said.TooSimple $simple
    Add-Answer 'Passwords' 'A new password with their own name in it' $said.OwnName $simple
    Add-Answer 'Passwords' 'The same password again' $said.OldOne $old
    Add-Answer 'Passwords' "A good new password with $length characters" $said.Good 'accepted'
    Add-Answer 'Passwords' 'Another new password on the same day' $said.Another $(if ($house.Passwords.KeepForDays) { 'refused' } else { 'accepted' })
    if ($said.Another -eq 'accepted') { $person += '-more' }      # then that is their password now
    # The rest needs two people who can log on. After a wrong answer they may have another password than they should.
    if ($said.Good -ne 'accepted' -or $said.Leaver -ne 'accepted, let in') { throw 'The two people did not get their new passwords' }

    Write-Step 'Wrong guesses'
    $said     = Invoke-Part Guesses $leaver $guesses
    $lockedAt = Get-Date
    Add-Answer 'Wrong guesses' "The right password after $($guesses - 1) wrong guesses" $said.TooFew 'let in'
    Add-Answer 'Wrong guesses' "The right password after $guesses wrong guesses" $said.Enough 'locked'

    # The rest of the test normally fits in the time that the account is locked, so it waits for that at the very end.
    # If the screen lock takes longer, it has to wait here, or it would miss the moment.
    $waitHere = $locked -lt $minutes + 4
    if ($waitHere) { Test-OpenAgain }

    # ---- Test Person logs on at PC01, and there is a USB stick in it -------------

    Write-Step 'Test Person logs on at PC01'
    Invoke-Part LogOnAtStart $person | Out-Null
    Restart-PC01 -WithStick
    Wait-Until 'Test Person is at their desktop' 5 { (Invoke-Part WhoIsThere).Person -eq 'test.person' }

    Write-Step 'USB storage'
    $said = Invoke-Part UsbStorage $person
    $usb  = if ($house.UsbStorage.Blocked) { 'not shown' } else { 'open allowed, save allowed' }
    Add-Answer 'USB storage' 'A stick that was already in when PC01 started' $said.SinceStart $usb
    Add-Answer 'USB storage' 'The same stick, pulled out and plugged in again' $said.PluggedIn $usb

    Write-Step 'Firewall'
    $said  = Invoke-Part Program -Number $door
    $ping  = Invoke-OnLinux "ping -c 1 -W 2 $pc01 > /dev/null && echo 'an answer' || echo 'no answer'"
    $knock = Invoke-OnLinux "timeout 3 bash -c '</dev/tcp/$pc01/$door' 2> /dev/null && echo 'an answer' || echo 'no answer'"
    Add-Answer 'Firewall' 'LX01 pings PC01' $ping 'an answer'
    Add-Answer 'Firewall' 'A program on PC01 lets itself in, and PC01 tries it' $said.Itself 'an answer'
    Add-Answer 'Firewall' 'LX01 tries the same program' $knock 'no answer'

    Write-Step 'Screen lock'
    Send-Key PC01 'a'
    Write-Note "Test Person pressed a key. Nobody touches PC01 from now on, and this takes $minutes minutes."
    $after  = (Invoke-Part Screen -Number $minutes).LockedAfter
    $right  = "locked after $minutes minutes"
    $answer = if ($after -eq 'never') { 'still open' } elseif ([math]::Abs($after - 60 * $minutes) -le 30) { $right } else { "locked after $after seconds" }
    Add-Answer 'Screen lock' 'Nobody touches PC01 any more' $answer $right

    Write-Step 'Old log-ons'
    $said = Invoke-Part CableOut $person, $leaver
    $kept = $house.LogOn.RememberLastPeople
    Add-Answer 'Old log-ons' 'The network cable is out, and the last person logs on' $said.Last $(if ($kept -ge 1) { 'let in' } else { 'kept out' })
    Add-Answer 'Old log-ons' 'The network cable is out, and the person before them logs on' $said.Before $(if ($kept -ge 2) { 'let in' } else { 'kept out' })

    if (-not $waitHere) { Test-OpenAgain }
}
catch {
    # A test that stops halfway has not proved anything about the rest, so that is a wrong answer too.
    $reason = $_.Exception.Message -replace '\s+', ' '
    Write-Bad "The test stopped here: $reason"
    $wrong++
    $table += "| The rest | Not tested | The test stopped: $reason | **no** |"
}
finally {
    Write-Step 'Cleaning up'
    Invoke-Part CleanUp | Out-Null
    Restart-PC01
    Remove-TestPeople
    Remove-Item $stick, ($stick -replace '\.vmdk$', '-flat.vmdk')
    Write-Good 'The two people and the USB stick are gone'
    Set-StayAwake $false
}

# ---- The answers ---------------------------------------------------------------

$verdict = if ($wrong) { "Wrong or missing: $wrong of the $($table.Count) answers." } else { "All $($table.Count) answers are right." }

# Save it, so there is proof of what worked and when.
@(
    '# Step 3 test'
    ''
    "Run on $(Get-Date -Format 'd MMMM yyyy, HH:mm') with ``scripts\9-Test-House-Rules.ps1``. **$verdict**"
    ''
    'Two made-up people try to break every house rule on PC01. The test looks at what really happens there,'
    'not at what DC01 says about it.'
    ''
    '| Rule | What was tried | What happened | Right? |'
    '|---|---|---|---|'
    $table
) | Set-Content -Encoding ascii (Join-Path $office.Repo 'results\step-3.md')

Write-Step $verdict
if ($wrong) { exit 1 }
