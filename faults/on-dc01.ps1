# Runs inside DC01. Causes, checks or repairs one of the faults. A check answers STATE=works or STATE=broken, and SEEN=why.
param([string]$Fault, [string]$Do)
$ErrorActionPreference = 'Stop'
$office = Import-PowerShellDataFile C:\Office\office.psd1
$staff  = "OU=Staff,OU=$($office.Company),$((Get-ADDomain).DistinguishedName)"
function New-Secret {
    $bytes = New-Object byte[] 32; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    ConvertTo-SecureString ('Aa1!' + [Convert]::ToBase64String($bytes)) -AsPlainText -Force
}
function Answer ([bool]$Works, [string]$Seen) { "STATE=$(if ($Works) { 'works' } else { 'broken' })"; "SEEN=$($Seen -replace '\s+', ' ')" }

switch ("$Do $Fault") {
    # 1. DC01 passes questions about the internet on to an address where nobody answers.
    'Break 1'  { Set-DnsServerForwarder -IPAddress ($office.Network.Router -replace '\.1$', '.11') -UseRootHint $false; Clear-DnsServerCache -Force }
    'Repair 1' { Set-DnsServerForwarder -IPAddress $office.Network.Router -UseRootHint $false; Clear-DnsServerCache -Force }

    # 2. PC01 and DC01 share a secret. DC01 gets a new one and PC01 doesn't know. Twice, because the last one still counts.
    'Break 2'  { 1..2 | ForEach-Object { Set-ADAccountPassword (Get-ADComputer PC01) -Reset -NewPassword (New-Secret) } }

    # PC01's account has to be in its drawer, or the house rules for PCs don't count there. A join by hand puts a new one elsewhere.
    'Check 2'  {
        $where = "$((Get-ADComputer PC01).DistinguishedName)"
        Answer ($where -like "*,OU=Computers,OU=$($office.Company),*") "PC01's account is $where"
    }
    'Repair 2' { Get-ADComputer PC01 | Where-Object DistinguishedName -notlike "*,OU=Computers,OU=$($office.Company),*" | Move-ADObject -TargetPath ($staff -replace '^OU=Staff', 'OU=Computers') }

    # 3. Somebody took Jun Jie out of the Design group by hand.
    'Break 3'  { Remove-ADGroupMember Design -Members (Get-ADUser -Filter "Department -eq 'Design' -and GivenName -eq 'Jun Jie'" -SearchBase $staff) -Confirm:$false }
    'Check 3'  {
        # Being let in is not enough. Rights for everybody, or Jun Jie as an admin, would end the complaint too.
        $who    = Get-ADUser -Filter "GivenName -eq 'Jun Jie'" -SearchBase $staff
        $mine   = @((Get-ADPrincipalGroupMembership $who).Name | Sort-Object -Descending)
        $nested = @((Get-ADGroupMember Design | Where-Object objectClass -eq 'group').Name)
        $folder = @((Get-Acl C:\Shares\Design).Access | ForEach-Object { "$($_.AccessControlType) $("$($_.IdentityReference)" -replace '^.*\\') $($_.FileSystemRights -replace ', Synchronize')" } | Sort-Object)
        $share  = @(Get-SmbShareAccess Design | ForEach-Object { "$($_.AccessControlType) $($_.AccountName -replace '^.*\\') $($_.AccessRight)" } | Sort-Object)
        $right  = "$mine" -eq 'Domain Users Design' -and -not $nested -and
            "$folder" -eq 'Allow Administrators FullControl Allow Design Modify Allow SYSTEM FullControl' -and
            "$share" -eq 'Allow Administrators Full Allow Design Change'
        Answer $right "Groups of $($who.Name): $($mine -join ', ')$(if ($nested) { ". Groups inside Design: $($nested -join ', ')" }). The folder: $($folder -join ', '). The share: $($share -join ', ')"
    }

    # 5. Something on PC01 keeps trying an old password for Hafiz.
    'Check 5'  {
        # Unlocked for a moment proves nothing. It has to stay open for longer than it took to lock again.
        # And no new wrong password may come in. Otherwise switching the lock-out off for everybody would count as a repair.
        $clock  = [Diagnostics.Stopwatch]::StartNew()
        $first  = $null
        $guess  = $false
        do {
            $who    = Get-ADUser -Filter "GivenName -eq 'Hafiz'" -SearchBase $staff -Properties LockedOut, badPasswordTime
            $locked = $who.LockedOut
            if ($null -eq $first) { $first = "$($who.badPasswordTime)" }
            if ("$($who.badPasswordTime)" -ne $first) { $guess = $true }
            if (-not $locked) { Start-Sleep -Seconds 3 }
        } until ($locked -or $clock.Elapsed.TotalSeconds -gt 80)
        $lock = Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4740; StartTime = (Get-Date).AddMinutes(-30) } -ErrorAction SilentlyContinue | Where-Object { $_.Properties[0].Value -eq $who.SamAccountName } | Select-Object -First 1
        Answer (-not $locked -and -not $guess) "locked: $locked, new wrong passwords: $(if ($guess) { 'yes' } else { 'no' }), watched for $([int]$clock.Elapsed.TotalSeconds) seconds$(if ($lock) { ", last locked at $($lock.TimeCreated.ToString('HH:mm:ss')) from $($lock.Properties[1].Value)" })"
    }
    'Repair 5' { Unlock-ADAccount (Get-ADUser -Filter "GivenName -eq 'Hafiz'" -SearchBase $staff) }
    default    { throw "DC01 can't $Do fault $Fault." }
}
