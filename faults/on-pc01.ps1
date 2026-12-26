# Runs inside PC01. Causes, checks or repairs one of the faults. A check answers STATE=works or STATE=broken, and SEEN=why.
param([string]$Fault, [string]$Do)
$ErrorActionPreference = 'Stop'
$office = Import-PowerShellDataFile C:\Office\office.psd1
$card   = (Get-NetAdapter -Physical | Select-Object -First 1).ifIndex
$task   = 'Label printer sync'
function Answer ([bool]$Works, [string]$Seen) { "STATE=$(if ($Works) { 'works' } else { 'broken' })"; "SEEN=$($Seen -replace '\s+', ' ')" }
function Find-Name ([string]$Name, [string]$Server) {
    Clear-DnsClientCache
    $ask = @{ Name = $Name; Type = 'A' }
    if ($Server) { $ask.Server = $Server }
    try { "$((Resolve-DnsName @ask -ErrorAction Stop | Where-Object IPAddress | Select-Object -First 1).IPAddress)" } catch { "no ($($_.Exception.Message))" }
}

# What does somebody see who logs on here now? This tries an account that doesn't exist. DC01 answers "wrong password" to
# that (1326). Any other answer means that PC01 didn't get as far as DC01.
Add-Type -Namespace Office -Name Windows -MemberDefinition @'
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool LogonUser(string account, string domain, string password, int kind, int provider, out IntPtr person);
'@
function Get-LogOnAnswer {
    $person = [IntPtr]::Zero
    if ([Office.Windows]::LogonUser('nobody.here', $office.ShortName, 'No-password-1', 2, 0, [ref]$person)) { 0 } else { [Runtime.InteropServices.Marshal]::GetLastWin32Error() }
}
function Get-Meaning ([int]$Code) { "$((New-Object ComponentModel.Win32Exception $Code).Message.TrimEnd('.')) (code $Code)" }

switch ("$Do $Fault") {
    'Check 1'  {
        # Ask DC01 itself. Another name server on this PC would open the websites and lose DC01 after the next restart.
        $web  = Find-Name 'www.msftconnecttest.com' $office.Machines.DC01.Address
        $mine = Find-Name "dc01.$($office.Domain)"
        $road = Test-Connection 1.1.1.1 -Count 1 -Quiet
        Answer ($web -match '^\d' -and $mine -eq $office.Machines.DC01.Address) "website name: $web. Straight to an address on the internet: $(if ($road) { 'works' } else { 'does not work' }). Office name: $mine"
    }
    'Check 2'  {
        # Tools such as nltest and Test-ComputerSecureChannel keep saying "fine" while the old connection to DC01 is open.
        # So throw away PC01's tickets and let it ask for a new one. For that it has to prove its secret again.
        # 0x3e7 is Windows itself, not the person who runs this.
        cmd.exe /c 'klist.exe -li 0x3e7 purge > nul 2>&1'
        foreach ($try in 1..5) {
            $said = @(cmd.exe /c "klist.exe -li 0x3e7 get cifs/dc01.$($office.Domain) 2>&1") -join ' '
            if ($said -match 'retrieved successfully|0xc000006a') { break }      # yes or no. Anything else: still looking for DC01
            Start-Sleep -Seconds 5
        }
        $good = $said -match 'retrieved successfully'
        $why  = if ($good) { 'gets a new ticket' } elseif ($said -match '0xc000006a') { 'is refused, because its secret is wrong' } else { "gets no answer ($said)" }
        Answer $good "PC01 asks DC01 for a new ticket and $why. nltest: $(@(cmd.exe /c "nltest.exe /sc_query:$($office.Domain) 2>&1") -match 'Connection Status')"
    }

    # 4. Somebody gave PC01 a public name server, as they do on a PC at home. Hardly anything changes until the next restart.
    'Break 4'  { Set-DnsClientServerAddress -InterfaceIndex $card -ServerAddresses 1.1.1.1, 1.0.0.1 }
    'Repair 4' { Set-DnsClientServerAddress -InterfaceIndex $card -ServerAddresses $office.Machines.DC01.Address; Clear-DnsClientCache; nltest.exe /dsgetdc:$($office.Domain) /force | Out-Null }
    'Check 4'  {
        $name  = Find-Name "dc01.$($office.Domain)"
        $short = try { "$([Net.Dns]::GetHostAddresses('dc01') | Where-Object AddressFamily -eq 'InterNetwork' | Select-Object -First 1)" } catch { 'not found' }
        # Straight after a repair, PC01 can still be looking for DC01. So ask again, unless the name server is wrong anyway.
        foreach ($try in 1..6) {
            $code = Get-LogOnAnswer
            if ($code -eq 1326 -or $name -ne $office.Machines.DC01.Address) { break }
            Start-Sleep -Seconds 5
        }
        # A public name server as the second one also works, until the day that DC01 is slow. So DC01 has to be the only one.
        $asks = (Get-DnsClientServerAddress -InterfaceIndex $card -AddressFamily IPv4).ServerAddresses -join ', '
        Answer ($name -eq $office.Machines.DC01.Address -and $code -eq 1326 -and $asks -eq $office.Machines.DC01.Address) "dc01.$($office.Domain): $name. dc01: $short. A log-on gets: $(Get-Meaning $code). Website: $(Find-Name 'www.msftconnecttest.com'). PC01 asks: $asks"
    }

    # 5. A forgotten task fetches the staff names from DC01 for a label printer, every minute, with an old password of Hafiz.
    # (The password is made up and never worked.) It tries three times. A try-out with a shared
    # folder was too slow: DC01 only counted one of the three tries there, so the account locked after more than two minutes.
    'Break 5'  {
        $try  = "1..3 | ForEach-Object { try { (New-Object DirectoryServices.DirectoryEntry('LDAP://dc01.$($office.Domain)', '$($office.ShortName)\hafiz.osman', 'Old-password-1')).RefreshCache() } catch { } }"
        $when = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 1)
        Register-ScheduledTask $task -Action (New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -Command `"$try`"") -Trigger $when -User SYSTEM -Force | Out-Null
        Start-ScheduledTask $task
    }
    'Repair 5' { Get-ScheduledTask $task -ErrorAction SilentlyContinue | Unregister-ScheduledTask -Confirm:$false }
    default    { throw "PC01 can't $Do fault $Fault." }
}
