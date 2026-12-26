# Runs inside DC01 for the backup test. Works in a folder of its own, C:\Shares\Backup-test, so no real file is at risk.
param([string]$Part)
$ErrorActionPreference = 'Stop'
$folder = 'C:\Shares\Backup-test'
$list   = 'C:\Office\backup-test.xml'
$flag   = 'C:\Office\backup-test.open'
$office = Import-PowerShellDataFile C:\Office\office.psd1

# Every file and folder with its fingerprint and with the list of who may open it.
function Get-Everything {
    $all = @{}
    foreach ($item in @(Get-Item $folder) + @(Get-ChildItem $folder -Recurse -Force)) {
        $all[$item.FullName] = @{
            Print  = if ($item.PSIsContainer) { 'folder' } else { (Get-FileHash -LiteralPath $item.FullName).Hash }
            Rights = (Get-Acl -LiteralPath $item.FullName).GetSecurityDescriptorSddlForm('Access')
        }
    }
    $all
}

switch ($Part) {

    # A folder like that of a real team: many small files, a few big ones, and some awkward ones.
    'Make' {
        New-Item -ItemType Directory $folder | Out-Null
        icacls.exe $folder /inheritance:r /grant:r 'SYSTEM:(OI)(CI)F' 'Administrators:(OI)(CI)F' "$($office.ShortName)\Design:(OI)(CI)M" | Out-Null
        New-SmbShare 'Backup-test' -Path $folder -FullAccess Administrators -ChangeAccess "$($office.ShortName)\Design" | Out-Null
        $dice = New-Object Random 20
        foreach ($client in 1..12) {
            $place = New-Item -ItemType Directory "$folder\Client $client\Drawings"
            foreach ($number in 1..40) {
                $bytes = New-Object byte[] $(if ($number -eq 1) { 8MB } else { $dice.Next(1KB, 200KB) })
                $dice.NextBytes($bytes)
                [IO.File]::WriteAllBytes("$place\lamp $number.dwg", $bytes)
            }
        }
        New-Item -ItemType Directory "$folder\Empty folder" | Out-Null
        New-Item "$folder\Empty file.txt" | Out-Null
        Set-Content "$folder\Caf$([char]0xE9) lighting.txt" 'A name with an accent'
        Set-Content "$folder\hidden.txt" 'Hidden'; (Get-Item "$folder\hidden.txt").Attributes = 'Hidden'
        $long = "$folder\$('long name ' * 12)".Trim(); New-Item -ItemType Directory $long | Out-Null; Set-Content "$long\deep.txt" 'Deep'
        # As long as Windows allows in Explorer. The frozen picture of the disk makes this path longer still.
        $deep = "$folder\$('a' * 100)"; New-Item -ItemType Directory $deep | Out-Null; Set-Content "$deep\$('b' * (245 - $deep.Length)).txt" 'Very long'
        New-Item -ItemType Directory "$folder\Only for admins" | Out-Null; Set-Content "$folder\Only for admins\pay.txt" 'Closed'
        icacls.exe "$folder\Only for admins" /inheritance:r /grant:r 'SYSTEM:(OI)(CI)F' 'Administrators:(OI)(CI)F' | Out-Null
        Set-Content "$folder\open.txt" 'Somebody has this file open during the backup'
        $all = Get-Everything
        $all | Export-Clixml $list
        "Files=$(@($all.Values | Where-Object Print -ne 'folder').Count)"
        "MB=$([math]::Round((Get-ChildItem $folder -Recurse -File -Force | Measure-Object Length -Sum).Sum / 1MB))"
        # Another program keeps one file open, so that nobody else can even read it.
        New-Item $flag -Force | Out-Null
        $program = "`$f = [IO.File]::Open('$folder\open.txt', 'Open', 'ReadWrite', 'None'); while (Test-Path '$flag') { Start-Sleep 1 }; `$f.Close()"
        Start-Process powershell.exe -WindowStyle Hidden "-NoProfile -Command $program"
        Start-Sleep -Seconds 4
        "Open=$(try { [IO.File]::ReadAllText("$folder\open.txt") | Out-Null; 'no' } catch { 'yes' })"
    }

    'Delete' {
        Remove-Item $flag -ErrorAction SilentlyContinue; Start-Sleep -Seconds 3
        # Right after a restore, Windows can still hold on to the folder for a moment.
        foreach ($try in 1..10) { try { Remove-Item $folder -Recurse -Force; break } catch { Start-Sleep -Seconds 2 } }
        "Gone=$(if (Test-Path $folder) { 'no' } else { 'yes' })"
    }

    'Check' {
        $was = Import-Clixml $list
        $now = if (Test-Path $folder) { Get-Everything } else { @{} }
        "Missing=$(@($was.Keys | Where-Object { -not $now.ContainsKey($_) }).Count)"
        "Changed=$(@($was.Keys | Where-Object { $now.ContainsKey($_) -and $now[$_].Print -ne $was[$_].Print }).Count)"
        "Extra=$(@($now.Keys | Where-Object { -not $was.ContainsKey($_) }).Count)"
        "Rights=$(@($was.Keys | Where-Object { $now.ContainsKey($_) -and $now[$_].Rights -ne $was[$_].Rights }).Count)"
        "Left=$(@(Get-ChildItem C:\Office\Backup -Force | Where-Object Name -in 'unpacked', 'parcel.tar', 'parcel-back.tar', 'frozen').Count)"
        "Share=$(try { if (@(Get-ChildItem '\\dc01\Backup-test').Count) { 'works' } else { 'empty' } } catch { 'closed' })"
        "Others=$(if ((Get-Acl $folder).Access | Where-Object { $_.IdentityReference -notmatch 'SYSTEM|Administrators' }) { 'yes' } else { 'no' })"
    }

    # The rest checks the watchman: does Get-BackupState.ps1 notice trouble? It gets its own folder with a made-up log.
    'States' {
        $place = 'C:\Office\backup-test-states'
        New-Item -ItemType Directory -Force $place | Out-Null
        Copy-Item C:\Office\Backup\Get-BackupState.ps1, C:\Office\Backup\Start-Backup.ps1, C:\Office\Backup\backup.psd1 $place
        $fresh = (Get-Date).AddHours(-1).ToString('yyyy-MM-dd HH:mm:ss'); $old = (Get-Date).AddHours(-50).ToString('yyyy-MM-dd HH:mm:ss')
        $logs = [ordered]@{ Never = @(); Good = "$fresh,Disk,good,1,", "$fresh,LX01,good,1,"; Old = "$old,Disk,good,1,", "$old,LX01,good,1,"; Failed = "$old,Disk,good,1,", "$fresh,Disk,failed,1,no room", "$fresh,LX01,good,1,"; NoLX01 = "$fresh,Disk,good,1,", "$fresh,LX01,failed,1,no answer"; Cut = "$fresh,Disk,good,1,", "$fresh,LX01,good,1," }
        foreach ($name in $logs.Keys) {
            Remove-Item "$place\backup-log.csv" -ErrorAction SilentlyContinue
            if ($logs[$name]) { @('Time,Copy,Result,Minutes,Detail') + $logs[$name] | Set-Content "$place\backup-log.csv" }
            if ($name -eq 'Cut') { (Get-Date).AddMinutes(-10).ToString('yyyy-MM-dd HH:mm:ss') | Set-Content "$place\busy.txt" }
            $copy = if ($name -eq 'NoLX01') { 'LX01' } else { 'Disk' }
            "$name=$((& "$place\Get-BackupState.ps1") -match "^$copy=" -replace "^$copy=" -replace ':.*')"
        }
        Remove-Item $place -Recurse
    }

    # Somebody has taken over DC01 and has its key. Can they read or wipe the copies on LX01?
    'Thief' {
        $door = "ssh.exe -i C:\Office\Backup\lx01-key -o BatchMode=yes -o ConnectTimeout=10 -o UserKnownHostsFile=C:\Office\Backup\known-hosts office-backup@$($office.Machines.LX01.Address)"
        # An empty file, because SSH on Windows waits for ever when its input is "nul".
        New-Item C:\Office\nothing.txt -Force | Out-Null
        $read = cmd.exe /c "$door `"cat /srv/office-backup/shares-*.tar`" < C:\Office\nothing.txt 2>&1" | Out-String
        # LX01 has to answer that this is not a copy. No answer at all would prove nothing.
        "Read=$(if ($read -match 'not a whole copy' -and $read.Length -lt 200) { 'refused' } else { 'something else' })"
        $wipe = cmd.exe /c "$door `"rm -f /srv/office-backup/shares-*`" < C:\Office\nothing.txt 2>&1" | Out-String
        $in   = cmd.exe /c "$door bash -i < C:\Office\nothing.txt 2>&1" | Out-String
        "Wipe=$(if ($wipe -match 'not a whole copy' -and $in -match 'not a whole copy') { 'refused' } else { 'something else' })"
        Remove-Item C:\Office\nothing.txt
    }

    'CleanUp' {
        Remove-Item $flag -ErrorAction SilentlyContinue; Start-Sleep -Seconds 2
        Get-SmbShare 'Backup-test' -ErrorAction SilentlyContinue | Remove-SmbShare -Force
        Remove-Item $folder, $list -Recurse -Force -ErrorAction SilentlyContinue
        "Clean=$(if (Test-Path $folder) { 'no' } else { 'yes' })"
    }
}
