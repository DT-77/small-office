#Requires -Version 5.1
#Requires -Modules ActiveDirectory, GroupPolicy

<#
.SYNOPSIS
    Reads the house rules, then changes Group Policy until it says the same.
.DESCRIPTION
    Runs on the domain controller. scripts\8-Set-House-Rules.ps1 starts it from the laptop.
      1. Checks the whole file. If there is one mistake in it, nothing is changed.
      2. Compares the rules with Group Policy and makes a plan. This part only reads.
      3. In practice mode it shows the plan and stops.
      4. Otherwise it carries out the plan and writes every change in the log.
    Group Policy keeps rules in objects (GPOs), and an object does nothing until it is linked to a place.
    The rules have four chapters, and each chapter becomes one object. The passwords are linked to the whole
    domain, because DC01 checks every password. The other three are linked to the drawer with the staff PCs.
    If somebody changed one of these rules by hand, that is a difference too, and it is put right.
.PARAMETER Rules
    The file with the house rules.
.PARAMETER Practice
    Show what would happen and change nothing. -WhatIf does the same.
.PARAMETER LogFile
    Every change is added to this file, one line each.
.EXAMPLE
    .\Set-HouseRules.ps1 house-rules.psd1 -Practice
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory, Position = 0)][string]$Rules,
    [Alias('WhatIf')][switch]$Practice,
    [string]$LogFile = 'C:\Office\rules-log.csv'
)
$ErrorActionPreference = 'Stop'
$office = Import-PowerShellDataFile C:\Office\office.psd1
$house  = Import-PowerShellDataFile $Rules

# Right after a start, Active Directory needs a moment before it answers.
$clock = [Diagnostics.Stopwatch]::StartNew()
while (-not ($domain = try { Get-ADDomain } catch { $null })) {
    if ($clock.Elapsed.TotalMinutes -gt 10) { throw 'Active Directory did not start within 10 minutes.' }
    Start-Sleep -Seconds 5
}
$pcs = "OU=Computers,OU=$($office.Company),$($domain.DistinguishedName)"

# The four chapters of the rules: the name of the object, the place it is linked to, and the two functions
# further down that read and write it.
$chapters = [ordered]@{
    Passwords  = @{ Object = 'House rules - Passwords';   Place = $domain.DistinguishedName; Read = 'Read-Template'; Write = 'Write-Template' }
    LogOn      = @{ Object = 'House rules - Log-on';      Place = $pcs;                      Read = 'Read-Template'; Write = 'Write-Template' }
    UsbStorage = @{ Object = 'House rules - USB storage'; Place = $pcs;                      Read = 'Read-Registry'; Write = 'Write-Registry' }
    Firewall   = @{ Object = 'House rules - Firewall';    Place = $pcs;                      Read = 'Read-Firewall'; Write = 'Write-Firewall' }
}

# One line for each setting in Windows: the rule in the file that it belongs to, which numbers make sense there, and
# what Windows calls it. Some rules need more than one setting.
# Windows counts the screen lock in seconds, so that number is multiplied by 60. It also locks a PC when the display
# goes off, and that normally happens after 5 minutes, or 3 on battery. So the display gets the same number, on mains
# (ACSettingIndex) and on battery (DCSettingIndex). Otherwise a longer time in the file would never count.
# In its own files Windows writes 4, in front of a number and 1, in front of a text.
$numbers = ConvertFrom-Csv @'
Chapter,Rule,From,To,Times,WrittenAs,Windows
Passwords,MinimumLength,8,14,1,{0},MinimumPasswordLength
Passwords,MixedCharacters,0,1,1,{0},PasswordComplexity
Passwords,OldOnesRefused,0,24,1,{0},PasswordHistorySize
Passwords,KeepForDays,0,998,1,{0},MinimumPasswordAge
Passwords,ExpireAfterDays,-1,999,1,{0},MaximumPasswordAge
Passwords,WrongGuesses,1,100,1,{0},LockoutBadCount
Passwords,LockedMinutes,1,1440,1,{0},LockoutDuration
Passwords,LockedMinutes,1,1440,1,{0},ResetLockoutCount
LogOn,LockScreenAfterMinutes,1,60,60,"4,{0}",MACHINE\Software\Microsoft\Windows\CurrentVersion\Policies\System\InactivityTimeoutSecs
LogOn,LockScreenAfterMinutes,1,60,60,"4,{0}",MACHINE\Software\Policies\Microsoft\Power\PowerSettings\3C0BC021-C8A8-4E07-A973-6B14CBCB2B7E\ACSettingIndex
LogOn,LockScreenAfterMinutes,1,60,60,"4,{0}",MACHINE\Software\Policies\Microsoft\Power\PowerSettings\3C0BC021-C8A8-4E07-A973-6B14CBCB2B7E\DCSettingIndex
LogOn,RememberLastPeople,0,10,1,"1,""{0}""",MACHINE\Software\Microsoft\Windows NT\CurrentVersion\Winlogon\CachedLogonsCount
UsbStorage,Blocked,0,1,1,{0},HKLM\Software\Policies\Microsoft\Windows\RemovableStorageDevices\Deny_All
UsbStorage,Blocked,0,1,1,{0},HKLM\Software\Policies\Microsoft\Windows\DeviceInstall\Restrictions\DenyDeviceIDs
UsbStorage,Blocked,0,1,1,{0},HKLM\Software\Policies\Microsoft\Windows\DeviceInstall\Restrictions\DenyDeviceIDsRetroactive
UsbStorage,Blocked,0,1,1,USB\Class_08,HKLM\Software\Policies\Microsoft\Windows\DeviceInstall\Restrictions\DenyDeviceIDs\1
'@

# What the firewall does with everything that isn't on the list. It is the same on every kind of network.
$firewall = [ordered]@{
    Enabled                 = 'True'
    DefaultInboundAction    = 'Block'
    DefaultOutboundAction   = 'Allow'      # LX01 decides what may leave the office
    AllowLocalFirewallRules = 'False'      # exceptions made on the PC itself don't count
    NotifyOnListen          = 'False'      # staff are never asked to allow a program
    LogBlocked              = 'True'       # the PC writes down what it refused
    LogMaxSizeKilobytes     = '16384'
}

# ---- 1. Check the file -------------------------------------------------------

$mistakes = @()
$wanted   = [ordered]@{ Passwords = [ordered]@{}; LogOn = [ordered]@{}; UsbStorage = [ordered]@{}; Firewall = [ordered]@{} }
foreach ($number in $numbers) {
    $value = if ($house[$number.Chapter]) { $house[$number.Chapter][$number.Rule] }
    if ($value -isnot [int] -or $value -lt [int]$number.From -or $value -gt [int]$number.To) {
        $mistakes += "$($number.Chapter), $($number.Rule): '$value' must be a whole number from $($number.From) to $($number.To)"
    }
    else { $wanted[$number.Chapter][$number.Windows] = $number.WrittenAs -f ($value * $number.Times) }
}
foreach ($chapter in 'Passwords', 'LogOn', 'UsbStorage') {
    foreach ($rule in $house[$chapter].Keys) {
        if ($rule -notin ($numbers | Where-Object Chapter -eq $chapter).Rule) { $mistakes += "$chapter, ${rule}: there is no rule with this name" }
    }
}
foreach ($name in $firewall.Keys) { $wanted.Firewall[$name] = $firewall[$name] }
foreach ($entry in $house.Firewall.LetIn) {
    if (-not $entry.DisplayName -or -not $entry.Protocol) { $mistakes += 'Firewall, LetIn: every line needs a DisplayName and a Protocol'; continue }
    $wanted.Firewall[$entry.DisplayName] = "$($entry.Protocol) $($entry.IcmpType)$($entry.LocalPort) from $($office.Network.Range)"
}
if ($mistakes) {
    $mistakes | Select-Object -Unique | ForEach-Object { "  NO  $_" }
    'Nothing was changed. Correct the file and run this again.'
    exit 1
}

# ---- Reading and writing the three parts of Group Policy ---------------------
# Each Read gives back the names and values that an object holds now. Each Write replaces all of them.
# Only the USB part looks at nothing but the settings on the list above.

# Passwords and log-on rules live in a text file, the security template. PowerShell has no command for it,
# so these two do what the Group Policy editor does.
function Get-ObjectFolder ($Object) { "$env:SystemRoot\SYSVOL\sysvol\$($domain.DNSRoot)\Policies\{$($Object.Id)}" }

function Read-Template ($Object) {
    $found = @{}
    $file  = "$(Get-ObjectFolder $Object)\Machine\Microsoft\Windows NT\SecEdit\GptTmpl.inf"
    if (Test-Path $file) {
        foreach ($line in Get-Content $file) {
            if ($line -match '^(.+?)\s*=\s*(.*)$' -and $Matches[1] -notin 'Unicode', 'signature', 'Revision') { $found[$Matches[1]] = $Matches[2] }
        }
    }
    $found
}

function Write-Template ($Object, $Values) {
    $folder = Get-ObjectFolder $Object
    $lines  = $Values.Keys | ForEach-Object { "$_ = $($Values[$_])" }
    $places = @($lines) -like 'MACHINE\*'
    New-Item -ItemType Directory -Force "$folder\Machine\Microsoft\Windows NT\SecEdit" | Out-Null
    @(
        '[Unicode]', 'Unicode=yes', '[Version]', 'signature="$CHICAGO$"', 'Revision=1'
        if ($places) { '[Registry Values]' } else { '[System Access]' }
        $lines
    ) | Set-Content -Encoding Unicode "$folder\Machine\Microsoft\Windows NT\SecEdit\GptTmpl.inf"

    # A PC only reads an object again when its version number goes up. The number is kept in two places, and they
    # must be the same. The long code says which part of Windows understands this file.
    $version = (Get-ADObject $Object.Path -Properties versionNumber).versionNumber + 1
    Set-Content -Encoding ascii "$folder\GPT.INI" '[General]', "Version=$version"
    Set-ADObject $Object.Path -Replace @{
        versionNumber            = $version
        gPCMachineExtensionNames = '[{827D319E-6EAC-11D2-A4EA-00C04F79F83A}{803E14A0-B4FB-11D0-A0D0-00A0C90F574B}]'
    }
}

# The USB rule is a few values in the registry of the PC, and they make two locks.
#   Deny_All        nobody gets into a stick, a drive, a phone or a disc. Windows only sets this lock when somebody
#                   logs on, and a stick that a program is using at that moment stays open.
#   DenyDeviceIDs   Windows never starts a USB drive at all, also not one that it already knows (Retroactive).
#                   Every USB drive says that it is a USB\Class_08. Mice and keyboards are Class_03.
function Read-Registry ($Object) {
    $found = @{}
    foreach ($name in $wanted.UsbStorage.Keys) {
        $value = try { Get-GPRegistryValue -Guid $Object.Id -Key (Split-Path $name) -ValueName (Split-Path $name -Leaf) }
                 catch [ArgumentException] { }      # not there yet
        if ($value.HasValue) { $found[$name] = [string]$value.Value }
    }
    $found
}

function Write-Registry ($Object, $Values) {
    foreach ($name in $Values.Keys) {
        $value = if ($Values[$name] -match '^\d+$') { @{ Type = 'DWord'; Value = [int]$Values[$name] } } else { @{ Type = 'String'; Value = $Values[$name] } }
        Set-GPRegistryValue -Guid $Object.Id -Key (Split-Path $name) -ValueName (Split-Path $name -Leaf) @value | Out-Null
    }
}

# The firewall has its own commands. -PolicyStore makes them write into Group Policy instead of this machine.
function Read-Firewall ($Object) {
    $found = @{}
    $store = "$($domain.DNSRoot)\$($Object.DisplayName)"
    $kinds = Get-NetFirewallProfile -PolicyStore $store
    foreach ($name in $firewall.Keys) { $found[$name] = @($kinds.$name | Select-Object -Unique) -join ' and ' }
    foreach ($rule in Get-NetFirewallRule -PolicyStore $store) {
        $what = $rule | Get-NetFirewallPortFilter
        $from = ($rule | Get-NetFirewallAddressFilter).RemoteAddress -replace '/255\.255\.255\.0$', '/24'
        $found[$rule.DisplayName] = "$($what.Protocol) $(if ($what.Protocol -like 'ICMP*') { $what.IcmpType } else { $what.LocalPort }) from $from"
        if ($rule.Enabled -ne 'True' -or $rule.Action -ne 'Allow' -or $rule.Direction -ne 'Inbound') { $found[$rule.DisplayName] += ', changed by hand' }
    }
    $found
}

function Write-Firewall ($Object, $Values) {
    $store = "$($domain.DNSRoot)\$($Object.DisplayName)"
    Set-NetFirewallProfile -PolicyStore $store -Name Domain, Private, Public @firewall
    Get-NetFirewallRule -PolicyStore $store | Remove-NetFirewallRule
    foreach ($entry in $house.Firewall.LetIn) {
        New-NetFirewallRule -PolicyStore $store @entry -Direction Inbound -Action Allow -RemoteAddress $office.Network.Range | Out-Null
    }
}

# ---- 2. Compare the rules with Group Policy ----------------------------------

# Turns the way Windows writes a value back into the number from the rules file.
function Get-PlainValue ($Number, [string]$Written) {
    $plain = $Written -replace '^\d,"?|"$'
    if (-not $Written) { 'not set' } elseif ($Number -and $plain -match '^-?\d+$') { $plain / $Number.Times } else { $Written }
}

# Is the object linked to its place, and switched on? The passwords must come first, before Windows' own rules for the domain.
function Test-Link ($Object, [string]$Place) {
    $link = (Get-GPInheritance -Target $Place).GpoLinks | Where-Object GpoId -eq $Object.Id
    $link -and $link.Enabled -and $Object.GpoStatus -eq 'AllSettingsEnabled' -and ($Place -ne $domain.DistinguishedName -or $link.Order -eq 1)
}

$objects = @{}
Get-GPO -All | ForEach-Object { $objects[$_.DisplayName] = $_ }

$plan = @(foreach ($chapter in $chapters.Keys) {
    $place  = $chapters[$chapter].Place
    $object = $objects[$chapters[$chapter].Object]
    $now    = if ($object) { & $chapters[$chapter].Read $object } else { @{} }
    foreach ($name in @($wanted[$chapter].Keys) + @($now.Keys) | Select-Object -Unique) {
        if ($now[$name] -ceq $wanted[$chapter][$name]) { continue }
        $number = $numbers | Where-Object { $_.Chapter -eq $chapter -and $_.Windows -eq $name }
        $new    = if ($number) { $house[$chapter][$number.Rule] } else { Get-PlainValue $number $wanted[$chapter][$name] }
        [pscustomobject]@{
            What    = if (-not $now.ContainsKey($name)) { 'NEW' } elseif ($wanted[$chapter].Contains($name)) { 'CHANGE' } else { 'DROP' }
            Chapter = $chapter
            Rule    = if ($number) { $number.Rule } else { $name }
            Detail  = if ($now.ContainsKey($name)) { "$(Get-PlainValue $number $now[$name]) -> $new" } else { $new }
        }
    }
    if (-not $object -or -not (Test-Link $object $place)) {
        [pscustomobject]@{ What = 'LINK'; Chapter = $chapter; Rule = 'counts for'; Detail = if ($place -eq $pcs) { 'every staff PC' } else { 'every account' } }
    }
})
# A rule that needs more than one setting is shown once.
$plan = @($plan | Group-Object Chapter, Rule, Detail | ForEach-Object { $_.Group[0] })

# ---- 3. Practice mode stops here ---------------------------------------------

if ($Practice) {
    $plan | ForEach-Object { '  ..  {0,-6}  {1,-10}  {2}: {3}' -f $_.What, $_.Chapter, $_.Rule, $_.Detail }
    "Changes to make: $($plan.Count). This was practice mode, so nothing was changed."
    exit 0
}

# ---- 4. Carry out the plan ---------------------------------------------------

# No log, no changes. If the log can't be written, the script stops here.
if ($plan) { [IO.File]::Open($LogFile, 'Append').Close() }

$done = $failed = 0
foreach ($chapter in $chapters.Keys) {
    $steps = @($plan | Where-Object Chapter -eq $chapter)
    if (-not $steps) { continue }
    $place  = $chapters[$chapter].Place
    $result = 'done'
    try {
        $object = $objects[$chapters[$chapter].Object]
        if (-not $object) { $object = New-GPO $chapters[$chapter].Object -Comment 'Made from rules\house-rules.psd1 in the small-office folder. Change that file, not this object.' }
        if ($steps.What -ne 'LINK') { & $chapters[$chapter].Write $object $wanted[$chapter] }

        # The link comes last. If the power goes off halfway, a new chapter that isn't finished doesn't count yet.
        if ($steps.What -eq 'LINK') {
            $object.GpoStatus = 'AllSettingsEnabled'
            if ((Get-GPInheritance -Target $place).GpoLinks.GpoId -contains $object.Id) { Set-GPLink -Guid $object.Id -Target $place -LinkEnabled Yes -Order 1 | Out-Null }
            else { New-GPLink -Guid $object.Id -Target $place -LinkEnabled Yes -Order 1 | Out-Null }
        }
    }
    catch { $result = "failed: $($_.Exception.Message)" }

    foreach ($step in $steps) {
        if ($result -eq 'done') { $done++ } else { $failed++ }
        [pscustomobject]@{
            Time    = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
            RunBy   = [Security.Principal.WindowsIdentity]::GetCurrent().Name
            What    = $step.What
            Chapter = $step.Chapter
            Rule    = $step.Rule
            Detail  = $step.Detail
            Result  = $result
        } | Export-Csv $LogFile -Append -NoTypeInformation -Encoding UTF8
        '  {0}  {1,-6}  {2,-10}  {3}: {4}' -f $(if ($result -eq 'done') { 'OK' } else { 'NO' }), $step.What, $step.Chapter, $step.Rule, $(if ($result -eq 'done') { $step.Detail } else { $result })
    }
}
if (-not $plan) { 'Nothing to do. Group Policy matches the rules.' }
elseif ($failed) { "Changes that failed: $failed of $($plan.Count). Fix the cause and run this again."; exit 1 }
else { "Changes made: $done. They are in the log." }
