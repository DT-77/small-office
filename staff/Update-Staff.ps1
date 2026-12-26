#Requires -Version 5.1
#Requires -Modules ActiveDirectory

<#
.SYNOPSIS
    Reads the staff list, then creates, moves or locks accounts until they match it.
.DESCRIPTION
    Runs on the domain controller. scripts\6-Update-Staff.ps1 starts it from the laptop.
      1. Checks the whole list. If there is one mistake in it, nothing is changed.
      2. Compares the list with the accounts and makes a plan. This part only reads.
      3. In practice mode it shows the plan and stops.
      4. Otherwise it carries out the plan and writes every change in the log.
    People are recognised by their staff number, because names can change and two people can share one.
    Nothing is ever deleted. Someone who has an account but is not on the list is only reported,
    so a list with lines missing can't lock anybody out.
.PARAMETER List
    The staff list, a CSV file.
.PARAMETER Practice
    Show what would happen and change nothing. -WhatIf does the same.
.PARAMETER LogFile
    Every change is added to this file, one line each.
.PARAMETER PasswordFile
    The first passwords of new accounts are added to this file. Hand them over, then delete it.
.EXAMPLE
    .\Update-Staff.ps1 staff.csv -Practice
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory, Position = 0)][string]$List,
    [Alias('WhatIf')][switch]$Practice,
    [string]$LogFile      = 'C:\Office\staff-log.csv',
    [string]$PasswordFile = 'C:\Office\first-passwords.csv'
)
$ErrorActionPreference = 'Stop'

# ---- Small helpers -----------------------------------------------------------

# Reads a date such as 2027-01-31, or 31/1/2027 as Excel writes it in Singapore.
function Read-Day ([string]$Text) {
    $day = [datetime]::MinValue
    if ([datetime]::TryParseExact($Text, [string[]]('yyyy-MM-dd', 'd/M/yyyy'), [cultureinfo]::InvariantCulture, 'None', [ref]$day)) { $day }
}

# Keeps only the letters a to z. An accent is taken off its letter first, so an e with dots becomes an e.
function Get-Letters ([string]$Name) {
    $Name.Normalize('FormD').ToLowerInvariant() -replace '[^a-z]'
}

# Makes an account name such as aisyah.rahman. If it is taken, the next one gets a 2.
function New-AccountName ($Person) {
    $name = @(Get-Letters $Person.FirstName; Get-Letters $Person.LastName) -ne '' -join '.'
    $name = $name.Substring(0, [math]::Min(18, $name.Length)).TrimEnd('.')      # Windows allows 20
    $try  = $name
    for ($number = 2; $try -in $script:taken; $number++) { $try = "$name$number" }
    $script:taken += $try
    $try
}

# Makes a random first password, without look-alikes such as 0 and O. Windows refuses a password
# with a part of the person's own name in it, so one of those is thrown away.
function New-FirstPassword ($Person) {
    $characters = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'
    $nameParts  = "$($Person.FirstName) $($Person.LastName)" -split '\W+' | Where-Object { $_.Length -gt 2 }
    do {
        $bytes = New-Object byte[] 64
        [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
        $picked = $bytes | Where-Object { $_ -lt 224 } | Select-Object -First 12 | ForEach-Object { $characters[$_ % 56] }
        $password = (-join $picked) -replace '(.{4})(.{4})(.{4})', '$1-$2-$3'
        $hasName = $nameParts | Where-Object { $password -like "*$_*" }
    } until ($password -cmatch '[a-z]' -and $password -cmatch '[A-Z]' -and $password -match '\d' -and -not $hasName)
    $password
}

# ---- 1. Check the list -------------------------------------------------------

$drawers = @{}
foreach ($name in 'Staff', 'Leavers', 'Groups') {
    $drawers[$name] = (Get-ADOrganizationalUnit -Filter "Name -eq '$name'").DistinguishedName
}
$teams = @{}      # the group of each department
Get-ADGroup -SearchBase $drawers.Groups -Filter * | ForEach-Object { $teams[$_.Name] = $_.DistinguishedName }

$people   = @(Import-Csv $List -Encoding UTF8)
$columns  = 'Number', 'FirstName', 'LastName', 'JobTitle', 'Department', 'LastDay'
$missing  = $columns | Where-Object { -not $people -or $_ -notin $people[0].PSObject.Properties.Name }
$mistakes = @(if ($missing) { "The list is empty, or its first line is not: $($columns -join ',')" })
$seen     = @{}
$line     = 1
if (-not $missing) {
    $people = @(foreach ($person in $people) {
        $line++
        foreach ($column in $columns) { $person.$column = "$($person.$column)".Trim() }
        if (-not ($columns | Where-Object { $person.$_ })) { continue }      # Excel can leave empty lines behind
        $team = $teams.Keys | Where-Object { $_ -eq $person.Department }
        if ($team) { $person.Department = $team }      # so that "design" becomes Design

        $name = "$($person.FirstName) $($person.LastName)".Trim()
        $wrong =
            if ($person.Number -notmatch '^[A-Z]\d{3}$') { 'the staff number must be a letter and three digits, such as K021' }
            elseif ($seen[$person.Number]) { "$($person.Number) is also on line $($seen[$person.Number])" }
            elseif ($name -match "[^\p{L}\p{M} .'\u2019/-]") { "the name '$name' has a strange character in it. In Excel, save the list as CSV UTF-8" }
            elseif (-not (Get-Letters $person.FirstName)) { 'the first name is missing' }
            elseif (-not $person.JobTitle) { 'the job title is missing' }
            elseif (-not $teams[$person.Department]) { "there is no department called '$($person.Department)'. Choose from $(($teams.Keys | Sort-Object) -join ', ')" }
            elseif ($person.LastDay -and -not (Read-Day $person.LastDay)) { "'$($person.LastDay)' is not a date. Write it like 2027-01-31" }
        if ($wrong) { $mistakes += "Line $line ($($person.Number) $name): $wrong." }
        $seen[$person.Number] = $line
        $person | Add-Member FullName $name -PassThru
    })
}
if ($mistakes) {
    $mistakes | ForEach-Object { "  NO  $_" }
    'Nothing was changed. Correct the list and run this again.'
    exit 1
}

# ---- 2. Compare the list with the accounts -----------------------------------

$accounts = @{}
Get-ADUser -LDAPFilter '(employeeID=*)' -Properties EmployeeID, DisplayName, Title, Department, Description, MemberOf | ForEach-Object {
    if ($accounts[$_.EmployeeID]) { throw "Two accounts have staff number $($_.EmployeeID): $($accounts[$_.EmployeeID].SamAccountName) and $($_.SamAccountName)." }
    $accounts[$_.EmployeeID] = $_
}
$script:taken = @((Get-ADObject -LDAPFilter '(sAMAccountName=*)' -Properties sAMAccountName).sAMAccountName)
$notes = @()

$plan = @(foreach ($person in $people) {
    $account   = $accounts[$person.Number]
    $lastDay   = Read-Day $person.LastDay
    $hasLeft   = $lastDay -and $lastDay -lt (Get-Date).Date
    $isLeaver  = $account -and $account.DistinguishedName -like "*,$($drawers.Leavers)"
    $teamsNow  = @($teams.Keys | Where-Object { $account -and $account.MemberOf -contains $teams[$_] }) -join ' and '
    if (-not $teamsNow) { $teamsNow = 'no department' }
    $what = $detail = $null

    if ($hasLeft) {
        # Also true if someone unlocked a leaver by hand, or gave them a group. Then it is simply done again.
        if ($account -and ($account.Enabled -or $account.MemberOf -or -not $isLeaver)) {
            $what, $detail = 'LOCK', "last day $($lastDay.ToString('d MMMM yyyy')), was in $teamsNow"
        }
    }
    elseif (-not $account -or $isLeaver) {
        # Every leaver has a description. A locked account without one is new, but was not finished the last time.
        $what   = if ($account.Description) { 'BACK' } else { 'NEW' }
        $detail = "$($person.FullName), $($person.JobTitle) in $($person.Department)"
    }
    else {
        # -cne also sees a difference between NADIA and Nadia, so a correction in the list is not missed.
        $changes = @(
            if ($teamsNow -ne $person.Department) { "$teamsNow -> $($person.Department)" }
            elseif ($account.Department -cne $person.Department) { "$($account.Department) -> $($person.Department)" }
            if ($account.Title -cne $person.JobTitle) { "$($account.Title) -> $($person.JobTitle)" }
            if ($account.DisplayName -cne $person.FullName) { "$($account.DisplayName) -> $($person.FullName)" }
        )
        if ($changes) { $what, $detail = 'MOVE', ($changes -join ', ') }
        if (-not $account.Enabled) { $notes += "$($account.SamAccountName) was locked by hand. This script leaves that alone." }
    }
    if ($what) {
        [pscustomobject]@{
            What    = $what
            Account = if ($account) { $account.SamAccountName } else { New-AccountName $person }
            Detail  = $detail
            Person  = $person
        }
    }
})
$order = @{ LOCK = 1; MOVE = 2; BACK = 3; NEW = 4 }      # taking access away comes first
$plan  = @($plan | Sort-Object { $order[$_.What] }, { $_.Person.Number })

$missingPeople = @($accounts.Values | Where-Object { -not $seen[$_.EmployeeID] -and $_.Enabled } | Sort-Object SamAccountName)
if ($missingPeople) {
    $notes += "$($missingPeople.Count) with an account are not on this list, and were left alone: $($missingPeople.SamAccountName -join ', ')"
}

# ---- 3. Practice mode stops here ---------------------------------------------

if ($Practice) {
    $plan | ForEach-Object { '  ..  {0,-4}  {1,-20}  {2}' -f $_.What, $_.Account, $_.Detail }
    $notes | ForEach-Object { "  --  $_" }
    "Changes to make: $($plan.Count). This was practice mode, so nothing was changed."
    exit 0
}

# ---- 4. Carry out the plan ---------------------------------------------------
# The drawer is always changed last. If the power goes off halfway, the account is still
# in its old drawer, so the next run sees that and does the whole step again.

# Fills in the job and gives the account one department. The old group goes first, so nobody ever has two.
function Set-Job ([string]$Name, $Person) {
    $lastName = if ($Person.LastName) { $Person.LastName } else { $null }
    Set-ADUser $Name -GivenName $Person.FirstName -Surname $lastName -DisplayName $Person.FullName -Title $Person.JobTitle -Department $Person.Department
    $now = (Get-ADUser $Name -Properties MemberOf).MemberOf
    foreach ($team in $teams.Values) {
        if ($now -contains $team -and $team -ne $teams[$Person.Department]) { Remove-ADGroupMember $team -Members $Name -Confirm:$false }
    }
    Add-ADGroupMember $teams[$Person.Department] -Members $Name
}

# Opens a locked account: a first password that must be changed, the job, and then the Staff drawer.
function Open-Account ([string]$Name, $Person) {
    $password = New-FirstPassword $Person
    [pscustomobject]@{ Account = $Name; Password = $password } | Export-Csv $PasswordFile -Append -NoTypeInformation
    Set-ADAccountPassword $Name -Reset -NewPassword (ConvertTo-SecureString $password -AsPlainText -Force)
    Set-ADUser $Name -ChangePasswordAtLogon $true -Enabled $true -Description $null
    Set-Job $Name $Person
    Get-ADUser $Name | Move-ADObject -TargetPath $drawers.Staff
}

# Locks an account and takes away every group. The account and its files stay.
function Close-Account ([string]$Name, $Person) {
    Set-ADUser $Name -Enabled $false -Description "Left on $((Read-Day $Person.LastDay).ToString('d MMMM yyyy'))"
    foreach ($group in (Get-ADUser $Name -Properties MemberOf).MemberOf) { Remove-ADGroupMember $group -Members $Name -Confirm:$false }
    Get-ADUser $Name | Move-ADObject -TargetPath $drawers.Leavers
}

# No log, no changes. If the log can't be written, the script stops here.
if ($plan) { [IO.File]::Open($LogFile, 'Append').Close() }

$failed = 0
foreach ($step in $plan) {
    $result = 'done'
    try {
        switch ($step.What) {
            'NEW' {
                # A new account starts out locked, next to the leavers, until everything is ready.
                if (-not $accounts[$step.Person.Number]) {
                    New-ADUser $step.Account -SamAccountName $step.Account -UserPrincipalName "$($step.Account)@$((Get-ADDomain).DNSRoot)" `
                        -EmployeeID $step.Person.Number -Path $drawers.Leavers -Enabled $false
                }
                Open-Account $step.Account $step.Person
            }
            'BACK' { Open-Account $step.Account $step.Person }
            'MOVE' { Set-Job $step.Account $step.Person }
            'LOCK' { Close-Account $step.Account $step.Person }
        }
    }
    catch { $result = "failed: $($_.Exception.Message)"; $failed++ }

    [pscustomobject]@{
        Time    = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        RunBy   = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        What    = $step.What
        Number  = $step.Person.Number
        Account = $step.Account
        Detail  = $step.Detail
        Result  = $result
    } | Export-Csv $LogFile -Append -NoTypeInformation -Encoding UTF8
    '  {0}  {1,-4}  {2,-20}  {3}' -f $(if ($result -eq 'done') { 'OK' } else { 'NO' }), $step.What, $step.Account, $(if ($result -eq 'done') { $step.Detail } else { $result })
}
$notes | ForEach-Object { "  --  $_" }
if (-not $plan) { 'Nothing to do. The accounts match the list.' }
elseif ($failed) { "Changes that failed: $failed of $($plan.Count). Fix the cause and run this again."; exit 1 }
else { "Changes made: $($plan.Count). They are in the log." }
