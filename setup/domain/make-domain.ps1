# Runs inside DC01. Makes it the domain controller: the one machine that knows every account and checks every log-on.

$ErrorActionPreference = 'Stop'
$office = Import-PowerShellDataFile C:\Office\office.psd1

# 1. Two parts of Windows Server that are not there by default: accounts (Active Directory) and names (DNS).
Install-WindowsFeature AD-Domain-Services, DNS -IncludeManagementTools -WarningAction SilentlyContinue | Out-Null
'  OK  Installed Active Directory and DNS'

# 2. The repair password starts DC01 when its accounts are broken. Read it and delete the file.
$repair = ConvertTo-SecureString (Get-Content C:\Office\repair.txt) -AsPlainText -Force
Remove-Item C:\Office\repair.txt

# 3. Make the domain. Windows normally restarts by itself here, but then this script could not
#    report back. The laptop restarts DC01 as soon as it has read these answers.
Install-ADDSForest -DomainName $office.Domain -DomainNetbiosName $office.ShortName -InstallDns `
    -SafeModeAdministratorPassword $repair -NoRebootOnCompletion -Force -WarningAction SilentlyContinue | Out-Null
"  OK  Made the domain $($office.Domain)"
