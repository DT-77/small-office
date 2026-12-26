# Runs once inside a new Windows machine, the first time it starts.
# The build script fills in the words in double curly brackets.

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force C:\Office | Out-Null
Start-Transcript C:\Office\first-start.log | Out-Null

# 1. VMware Tools lets the laptop talk to this machine, and makes the screen and mouse work properly.
$tools = (Get-Volume | Where-Object FileSystemLabel -eq 'VMware Tools').DriveLetter
$install = Start-Process "${tools}:\setup.exe" -ArgumentList '/S /v "/qn REBOOT=R"' -Wait -PassThru
"VMware Tools finished with code $($install.ExitCode). 0 is good, and 3010 means good after a restart."

# 2. A fixed address on the office network. LX01 is the way out and answers name questions.
$card = (Get-NetAdapter -Physical | Select-Object -First 1).ifIndex
New-NetIPAddress -InterfaceIndex $card -IPAddress '{{ADDRESS}}' -PrefixLength 24 -DefaultGateway '{{ROUTER}}' | Out-Null
Set-DnsClientServerAddress -InterfaceIndex $card -ServerAddresses '{{ROUTER}}'
Set-DnsClientGlobalSetting -SuffixSearchList '{{DOMAIN}}'

# 3. Windows ignores pings by default. Answer them, but only from the office.
New-NetFirewallRule -DisplayName 'Office: answer pings' -Direction Inbound -Protocol ICMPv4 -IcmpType 8 `
    -RemoteAddress '{{RANGE}}' -Action Allow | Out-Null

# 4. Stop logging in by itself, and forget the password that was used for it.
$logon = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Set-ItemProperty $logon AutoAdminLogon '0'
Remove-ItemProperty $logon DefaultPassword, AutoLogonCount -ErrorAction SilentlyContinue

# 5. Windows Setup keeps a copy of its answer file, with the password still readable. Delete it.
Remove-Item C:\Windows\Panther\unattend*.xml -Force

# 6. Tell the build script that this machine is ready.
Stop-Transcript | Out-Null
Set-Content C:\Office\ready.txt (Get-Date -Format s)
