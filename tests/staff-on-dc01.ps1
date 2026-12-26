# Runs inside DC01. Says what the accounts look like now, so that the test can compare before and after.
param([string]$Number, [switch]$CleanUp)

$ErrorActionPreference = 'Stop'
$office  = Import-PowerShellDataFile C:\Office\office.psd1
$company = "OU=$($office.Company),$((Get-ADDomain).DistinguishedName)"
$person  = Get-ADUser -Filter "EmployeeID -eq '$Number'" -Properties MemberOf

# The test deletes its own person, and nobody else. The staff script never deletes anyone.
if ($CleanUp) {
    if ($person) {
        Remove-Item "C:\Shares\*\$($person.SamAccountName).txt"
        Remove-ADUser $person -Confirm:$false
    }
    Remove-Item C:\Office\test-log.csv -ErrorAction SilentlyContinue
}

# Turns a list into a short fingerprint. If one thing in the list is different, so is the fingerprint.
function Get-Fingerprint ([string[]]$Lines) {
    $bytes = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($Lines -join "`n"))
    -join ($bytes[0..7] | ForEach-Object { $_.ToString('x2') })
}

# Every time Active Directory changes something, that thing gets a new number (uSNChanged).
$accounts = Get-ADUser  -SearchBase $company -Filter * -Properties uSNChanged, EmployeeID | Sort-Object DistinguishedName
$groups   = Get-ADGroup -SearchBase $company -Filter * -Properties uSNChanged | Sort-Object DistinguishedName
$rights   = Get-ChildItem C:\Shares -Directory | ForEach-Object { "$($_.Name) $((Get-Acl $_.FullName).Sddl)" }
$log      = if (Test-Path C:\Office\test-log.csv) { Get-Content C:\Office\test-log.csv }

"Everything=$(Get-Fingerprint (($accounts + $groups | ForEach-Object { "$($_.DistinguishedName) $($_.uSNChanged)" }) + $rights + $log))"
"Others=$(Get-Fingerprint ($accounts | Where-Object EmployeeID -ne $Number | ForEach-Object { "$($_.DistinguishedName) $($_.uSNChanged)" }))"

# What is left of someone after they leave: a locked account without groups, and their files.
$person = Get-ADUser -Filter "EmployeeID -eq '$Number'" -Properties MemberOf
"Locked=$(if ($person -and -not $person.Enabled -and -not $person.MemberOf) { 'yes' } else { 'no' })"
"Files=$(if ($person) { @(Get-ChildItem "C:\Shares\*\$($person.SamAccountName).txt").Directory.Name -join ',' })"
