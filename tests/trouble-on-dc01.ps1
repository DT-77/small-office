# Runs inside DC01 for the test of the Monday report. Makes real trouble with the backup disk and an account, and takes it away again.
param([string]$Part)
$ErrorActionPreference = 'Stop'
$place = "OU=Staff,OU=Kelip Lighting,$((Get-ADDomain).DistinguishedName)"
switch ($Part) {
    'Make' {
        # What is left of a test that was cut off
        Get-ADUser -Filter "SamAccountName -like 'report.*'" -SearchBase $place | Where-Object SamAccountName -in 'report.test', 'report.locked' | Remove-ADUser -Confirm:$false
        # An account that nobody uses, and one that is locked and should stay out of the report.
        foreach ($name in 'Report Test', 'Report Locked') { New-ADUser $name -SamAccountName $name.Replace(' ', '.').ToLower() -Path $place }
        $secret = New-Object byte[] 24; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($secret)
        Set-ADAccountPassword report.test -Reset -NewPassword (ConvertTo-SecureString ('Aa1!' + [Convert]::ToBase64String($secret)) -AsPlainText -Force)
        Enable-ADAccount report.test
        # The backup disk drops out.
        Get-Volume | Where-Object FileSystemLabel -eq 'Office backup' | Get-Partition | Get-Disk | Set-Disk -IsOffline $true
        'MADE=yes'
    }
    'CleanUp' {
        # The disk first. If the rest goes wrong, there is at least a backup tonight.
        Get-Disk | Where-Object { $_.IsOffline -and -not $_.IsBoot } | Set-Disk -IsOffline $false
        Get-ADUser -Filter "SamAccountName -like 'report.*'" -SearchBase $place | Where-Object SamAccountName -in 'report.test', 'report.locked' | Remove-ADUser -Confirm:$false
        "CLEAN=$(if ((Get-ADUser -Filter "SamAccountName -like 'report.*'") -or (Get-Disk | Where-Object IsOffline)) { 'no' } else { 'yes' })"
    }
}
