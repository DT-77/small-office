# Small helpers that the other scripts share. Each one does a single job.

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

# ---- Messages on the screen --------------------------------------------------

function Write-Step ([string]$Text) { Write-Host "`n$Text" -ForegroundColor Cyan }
function Write-Good ([string]$Text) { Write-Host "  OK  $Text" -ForegroundColor Green }
function Write-Bad  ([string]$Text) { Write-Host "  NO  $Text" -ForegroundColor Red }
function Write-Note ([string]$Text) { Write-Host "      $Text" }

# Waits until something is true, and gives up after a set number of minutes.
function Wait-Until ([string]$What, [int]$Minutes, [scriptblock]$Ready) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while (-not (& $Ready)) {
        if ($clock.Elapsed.TotalMinutes -ge $Minutes) { throw "$What did not happen within $Minutes minutes." }
        Write-Progress -Activity $What -Status ('{0:mm\:ss} so far' -f $clock.Elapsed)
        Start-Sleep -Seconds 3
    }
    Write-Progress -Activity $What -Completed
    Write-Good ('{0} ({1:mm\:ss})' -f $What, $clock.Elapsed)
}

# Keeps the laptop awake while a long test runs. Otherwise Windows puts it to sleep, and the machines with it.
# The laptop's own screen may still go off. Closing this PowerShell window also ends it.
function Set-StayAwake ([bool]$On) {
    Add-Type -Namespace Office -Name Power -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint wanted);'
    $wanted = if ($On) { '0x80000001' } else { '0x80000000' }      # 8 is "from now on", 1 is "don't sleep"
    if ([Office.Power]::SetThreadExecutionState($wanted) -eq 0) { Write-Note 'The laptop may go to sleep. Move the mouse now and then.' }
}

# ---- Where things are --------------------------------------------------------

# Reads office.psd1 and finds VMware and the folders on this laptop.
function Get-Office {
    $repo   = Split-Path (Split-Path $PSScriptRoot)
    $office = Import-PowerShellDataFile (Join-Path $repo 'office.psd1')
    $office.Repo          = $repo
    $office.DownloadsPath = Join-Path $office.Folder 'downloads'
    $office.MachinesPath  = Join-Path $office.Folder 'machines'
    $office.PrivatePath   = Join-Path $office.Folder 'private'

    $key = 'HKLM:\SOFTWARE\WOW6432Node\VMware, Inc.\VMware Workstation', 'HKLM:\SOFTWARE\VMware, Inc.\VMware Workstation' |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $key) { throw 'VMware Workstation is not installed.' }
    $office.VMware = (Get-ItemProperty $key).InstallPath

    New-Item -ItemType Directory -Force $office.DownloadsPath, $office.MachinesPath | Out-Null
    if (-not (Test-Path $office.PrivatePath)) {
        New-Item -ItemType Directory $office.PrivatePath | Out-Null
        # Only you may open this folder. SSH also refuses to use a key that others can read.
        & icacls.exe $office.PrivatePath /inheritance:r /grant:r "${env:USERNAME}:(OI)(CI)F" | Out-Null
    }
    $office
}

# Where VMware keeps one machine, for example C:\SmallOffice\machines\LX01\LX01.vmx
function Get-MachineFile ([string]$Name) {
    if (-not $office.Machines.ContainsKey($Name)) { throw "There is no machine called $Name in office.psd1." }
    Join-Path $office.MachinesPath "$Name\$Name.vmx"
}

# ---- Passwords ---------------------------------------------------------------

# Makes a random password of 12 characters, with small letters, capitals and digits.
function New-RandomPassword {
    $characters = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'   # 56, without look-alikes such as 0 and O
    do {
        $bytes = New-Object byte[] 64
        [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
        $picked = $bytes | Where-Object { $_ -lt 224 } | Select-Object -First 12 | ForEach-Object { $characters[$_ % 56] }
        $password = (-join $picked) -replace '(.{4})(.{4})(.{4})', '$1-$2-$3'
    } until ($password -cmatch '[a-z]' -and $password -cmatch '[A-Z]' -and $password -match '\d')
    $password
}

# Gives the password of one machine, and makes a random one the first time.
# Windows encrypts the file, so only this Windows account on this laptop can open it.
function Get-MachinePassword ([string]$Name) {
    $file = Join-Path $office.PrivatePath "$Name-password.xml"
    if (-not (Test-Path $file)) { ConvertTo-SecureString (New-RandomPassword) -AsPlainText -Force | Export-Clixml $file }
    (New-Object Net.NetworkCredential('', (Import-Clixml $file))).Password
}

# Scrambles a password the way Linux stores it. It cannot be turned back into the password.
function Get-LinuxPasswordHash ([string]$Password) {
    $start = New-Object Diagnostics.ProcessStartInfo "$env:ProgramFiles\Git\usr\bin\openssl.exe", 'passwd -6 -stdin'
    $start.UseShellExecute = $false
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $openssl = [Diagnostics.Process]::Start($start)
    # Windows can put hidden characters in front of what it sends to a program, and then the password never works.
    # They land on the first line, so that line is empty. Only the answer to the second line counts.
    $bytes = [Text.Encoding]::ASCII.GetBytes("`n$Password`n")
    $openssl.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
    $openssl.StandardInput.BaseStream.Close()
    $openssl.StandardOutput.ReadToEnd().Trim().Split("`n")[-1]
}

# ---- Making a new machine ----------------------------------------------------

# Makes the folder for a new machine. An existing one is only deleted if you asked for that with -Rebuild.
function New-MachineFolder ([string]$Name, [bool]$Rebuild) {
    $folder = Split-Path (Get-MachineFile $Name)
    if (Test-Path $folder) {
        if (-not $Rebuild) { throw "$Name is already here. Add -Rebuild to delete it and build a new one." }
        if (Test-MachineRunning $Name) { Invoke-VMrun stop $Name hard | Out-Null }
        # DC01's backup disk is in the same folder, and a new DC01 is exactly when somebody may need it.
        if (Test-Path "$folder\$Name-backup*.vmdk") {
            $safe = New-Item -ItemType Directory (Join-Path $office.MachinesPath "$Name-old-backup-$(Get-Date -Format yyyyMMdd-HHmmss)")
            Move-Item "$folder\$Name-backup*.vmdk" $safe
            Write-Good "Kept the old backup disk in $safe"
        }
        Remove-Item $folder -Recurse -Force
        Write-Good "Deleted the old $Name"
    }
    New-Item -ItemType Directory $folder | Out-Null
    $folder
}

# Fills in every {{WORD}} in the set-up files and puts them on a small CD image for the new machine.
# It is kept in the private folder, because it holds the machine's first password.
function New-SetupDisc ([string]$Name, [string]$From, [hashtable]$Words, [string]$Label) {
    $filled = Join-Path $office.PrivatePath "$Name-setup"
    $disc   = "$filled.iso"
    New-Item -ItemType Directory -Force $filled | Out-Null
    foreach ($file in Get-ChildItem (Join-Path $office.Repo $From) -File) {
        $text = [IO.File]::ReadAllText($file.FullName) -replace "`r`n", "`n"
        foreach ($word in $Words.Keys) { $text = $text.Replace("{{$word}}", $Words[$word]) }
        if ($text -match '\{\{\w+\}\}') { throw "$($file.Name) still has $($Matches[0]) in it." }
        [IO.File]::WriteAllText((Join-Path $filled $file.Name), $text)
    }
    & (Join-Path $office.VMware 'mkisofs.exe') -quiet -J -r -V $Label -o $disc $filled
    if ($LASTEXITCODE -ne 0) { throw 'Could not make the set-up disc.' }
    Remove-Item $filled -Recurse -Force
    $disc
}

# Writes the .vmx file: VMware's list of the parts inside one machine.
function New-MachineFile ([string]$Name, [string]$GuestType, [Collections.IDictionary]$Parts) {
    $machine = $office.Machines[$Name]
    $list = [ordered]@{
        '.encoding'                    = 'UTF-8'
        'config.version'               = '8'
        'virtualHW.version'            = '21'
        'displayName'                  = "$Name ($($office.Company))"
        'guestOS'                      = $GuestType
        'memsize'                      = $machine.MemoryMB
        'numvcpus'                     = $machine.Processors
        'cpuid.coresPerSocket'         = $machine.Processors
        'nvram'                        = "$Name.nvram"

        # Start like a modern PC, and only run start-up code that is signed.
        'firmware'                     = 'efi'
        'uefi.secureBoot.enabled'      = 'TRUE'
        'uefi.secureBoot.PK.resetOnce' = 'TRUE'

        # The disk, the CD drives, and the slots that disk and network cards plug into.
        'nvme0.present'                = 'TRUE'
        'nvme0:0.present'              = 'TRUE'
        'nvme0:0.fileName'             = "$Name.vmdk"
        'sata0.present'                = 'TRUE'
        'pciBridge0.present'           = 'TRUE'
        'vmci0.present'                = 'TRUE'
        'usb.present'                  = 'TRUE'
        'ehci.present'                 = 'TRUE'
        'usb_xhci.present'             = 'TRUE'
        'floppy0.present'              = 'FALSE'

        # Shut down properly instead of pulling the plug, and keep the clock right.
        'powerType.powerOff'           = 'soft'
        'powerType.reset'              = 'soft'
        'tools.syncTime'               = 'TRUE'
    }
    foreach ($number in 4..7) {
        $list["pciBridge$number.present"]    = 'TRUE'
        $list["pciBridge$number.virtualDev"] = 'pcieRootPort'
        $list["pciBridge$number.functions"]  = '8'
    }
    foreach ($part in $Parts.Keys) { $list[$part] = $Parts[$part] }

    $list.GetEnumerator() | ForEach-Object { '{0} = "{1}"' -f $_.Key, $_.Value } |
        Out-File -Encoding ascii (Get-MachineFile $Name)
}

# Puts a CD in one of the drives of a new machine.
function Add-Disc ([Collections.IDictionary]$Parts, [int]$Drive, [string]$DiscFile) {
    $Parts["sata0:$Drive.present"]    = 'TRUE'
    $Parts["sata0:$Drive.deviceType"] = 'cdrom-image'
    $Parts["sata0:$Drive.fileName"]   = $DiscFile
}

# Shuts a finished machine down, takes its CDs out, deletes the set-up disc and starts it again.
function Complete-Machine ([string]$Name) {
    $file = Get-MachineFile $Name
    Invoke-VMrun stop $Name soft | Out-Null
    (Get-Content $file) -notmatch '^sata0:' | Out-File -Encoding ascii $file
    Remove-Item (Join-Path $office.PrivatePath "$Name-setup.iso")
    Invoke-VMrun start $Name nogui | Out-Null
}

# ---- Talking to VMware and to the machines -----------------------------------

# Tells VMware to do one thing with one machine, for example: Invoke-VMrun start LX01 nogui
# Anything that happens inside the machine needs its password as well, so add -Inside.
function Invoke-VMrun ([string]$Do, [string]$Name, [string[]]$More = @(), [switch]$Inside) {
    $login = @()
    # The .\ means "this machine's own account". Without it, DC01 refuses the log-on from the moment it becomes
    # the domain controller until it has restarted. PC01 could also mistake it for the domain's kelipadmin.
    if ($Inside) { $login = '-gu', ".\$($office.Admin)", '-gp', (Get-MachinePassword $Name) }
    $answer = & (Join-Path $office.VMware 'vmrun.exe') -T ws @login $Do (Get-MachineFile $Name) @More | Out-String
    if ($LASTEXITCODE -ne 0) { throw "VMware could not do '$Do' with ${Name}: $($answer.Trim())" }
    $answer.Trim()
}

function Test-MachineRunning ([string]$Name) {
    $running = & (Join-Path $office.VMware 'vmrun.exe') -T ws list | Out-String
    $running -like "*$(Get-MachineFile $Name)*"
}

# True while a VMware window shows this machine. That window keeps the machine to itself, so a script can't save it
# or change what is plugged in. After a crash the lock can stay behind, so there must be a window too.
function Test-WindowOpen ([string]$Name) {
    [bool](Get-Process vmware -ErrorAction SilentlyContinue) -and (Test-Path "$(Get-MachineFile $Name).lck")
}

# Runs a command on LX01 over SSH, logging in with the key instead of a password.
function Invoke-OnLinux ([string]$Command) {
    $address = Invoke-VMrun readVariable LX01 guestVar, ip
    if (-not $address) { throw 'LX01 has no network address yet.' }
    & ssh.exe -q -i (Join-Path $office.PrivatePath 'lx01-key') -o BatchMode=yes -o ConnectTimeout=5 `
        -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$(Join-Path $office.PrivatePath 'known-hosts')" `
        "$($office.Admin)@$address" $Command.Replace('"', '\"')
    if ($LASTEXITCODE -ne 0) { throw "LX01 did not answer, or could not run: $Command" }
}

# Copies one file from LX01 to the laptop.
function Copy-FromLinux ([string]$There, [string]$Here) {
    & scp.exe -q -i (Join-Path $office.PrivatePath 'lx01-key') -o BatchMode=yes -o ConnectTimeout=5 `
        -o "UserKnownHostsFile=$(Join-Path $office.PrivatePath 'known-hosts')" `
        "$($office.Admin)@$(Invoke-VMrun readVariable LX01 guestVar, ip):$There" $Here
    if ($LASTEXITCODE -ne 0) { throw "Could not copy $There from LX01." }
}

# Copies one file into a Windows machine, or back out of it.
function Copy-ToWindows   ([string]$Name, [string]$Here, [string]$There) { Invoke-VMrun CopyFileFromHostToGuest $Name $Here, $There -Inside | Out-Null }
function Copy-FromWindows ([string]$Name, [string]$There, [string]$Here) { Invoke-VMrun CopyFileFromGuestToHost $Name $There, $Here -Inside | Out-Null }

# Copies a script into a Windows machine, runs it there and brings back everything it said.
function Invoke-OnWindows ([string]$Name, [string]$Script, [string[]]$Arguments = @(), [string]$Folder = 'C:\Office') {
    $inside  = "$Folder\$(Split-Path $Script -Leaf)"
    $answers = Join-Path $env:TEMP "$Name-answers.txt"
    Copy-ToWindows $Name $Script $inside
    # chcp 65001 makes Windows write plain UTF-8, so a name with an accent survives the trip.
    $command = "@chcp 65001 > nul & " +
        "powershell.exe -NoProfile -ExecutionPolicy Bypass -File $inside $Arguments > C:\Office\answers.txt 2>&1"
    $problem = $null
    # Not runProgramInGuest: that puts quotation marks around the command, and the last one would reach
    # the script as one more argument. The "" stands for "no other program needed to read this".
    try { Invoke-VMrun runScriptInGuest $Name '""', $command -Inside | Out-Null } catch { $problem = $_ }
    Copy-FromWindows $Name 'C:\Office\answers.txt' $answers
    $said = Get-Content $answers -Encoding UTF8
    # Take the answers away, so that old ones can never pass for new ones.
    Remove-Item $answers
    Invoke-VMrun deleteFileInGuest $Name 'C:\Office\answers.txt' -Inside | Out-Null
    if ($problem) {
        # Under each message Windows adds where in the script it was, and says it all a second time. -Verbose still shows that.
        Write-Verbose ($said -join "`n")
        $skip  = $false
        $short = foreach ($line in $said) {
            if ($line -match '^At .+:\d+ char:\d+') { $skip = $true }
            elseif (-not "$line".Trim()) { $skip = $false }
            elseif (-not $skip) { $line }
        }
        throw "$(Split-Path $Script -Leaf) had a problem inside ${Name}:`n$($short -join "`n")"
    }
    $said
}

# Presses a key in a machine, as if somebody sat at its keyboard.
function Send-Key ([string]$Name, [string]$Key) {
    & (Join-Path $office.VMware 'vmcli.exe') (Get-MachineFile $Name) MKS sendKeySequence $Key
    if ($LASTEXITCODE -ne 0) { throw "VMware could not press a key in $Name." }
}

# Shows what a script inside a machine said, in the same colours as the rest.
function Show-Answers ([string[]]$Lines) {
    foreach ($line in $Lines) {
        $colour = if ($line -like '  OK  *') { 'Green' } elseif ($line -like '  NO  *') { 'Red' } else { 'Gray' }
        Write-Host $line -ForegroundColor $colour
    }
}

# Switches a machine off and on again. Asking for a restart is not enough: the machine still
# answers for a moment while it shuts down, and then it looks ready when it is not.
function Restart-Machine ([string]$Name) {
    if ($Name -eq 'DC01') { Wait-OfficeBackup }
    Invoke-VMrun stop $Name soft | Out-Null
    Invoke-VMrun start $Name nogui | Out-Null
}

# Runs a script on LX01 as root. The first line is thrown away, for the same reason as above. sudo reads
# the password from the second line, and bash runs the rest.
# -k makes sudo always ask, so the password can never end up in the script itself.
function Invoke-OnLinuxAsRoot ([string]$Script) {
    $text = "`n$(Get-MachinePassword LX01)`n$($Script -replace "`r", '')`nexit`n"
    $text | & ssh.exe -q -i (Join-Path $office.PrivatePath 'lx01-key') -o BatchMode=yes -o ConnectTimeout=5 `
        -o "UserKnownHostsFile=$(Join-Path $office.PrivatePath 'known-hosts')" `
        "$($office.Admin)@$(Invoke-VMrun readVariable LX01 guestVar, ip)" "read -r skip; sudo -k -S -p '' bash -s -e 2>&1" |
        Where-Object { $_ }      # sudo starts with an empty line
    if ($LASTEXITCODE -ne 0) { throw 'LX01 could not finish that script.' }
}

# True once Ubuntu has started. The first time, cloud-init is still busy with the set-up files, so wait for it.
function Test-LinuxReady {
    try { Invoke-OnLinux 'cloud-init status --wait > /dev/null; true'; $true } catch { $false }
}

# True once Windows has started and first-start.ps1 has finished.
# A question that is asked just when Windows restarts may never get an answer. So this one gives up after a minute.
function Test-WindowsReady ([string]$Name) {
    if (-not (Test-Answer $Name 'fileExistsInGuest' '"C:\Office\ready.txt"')) { return $false }
    if ($Name -ne 'DC01') { return $true }
    # Windows on DC01 is there some seconds before the accounts are. Before script 5 has run, there are no accounts to wait for.
    $ask = 'if (Get-Service NTDS -ErrorAction SilentlyContinue) { try { Get-ADDomain -ErrorAction Stop | Out-Null } catch { exit 1 } }'
    $ask = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($ask))      # so that no quotation mark gets lost on the way
    Test-Answer DC01 'runProgramInGuest' "`"C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe`" -NoProfile -EncodedCommand $ask"
}
function Test-Answer ([string]$Name, [string]$Do, [string]$More) {
    $ask = New-Object Diagnostics.ProcessStartInfo (Join-Path $office.VMware 'vmrun.exe')
    $ask.Arguments = "-T ws -gu `".\$($office.Admin)`" -gp `"$(Get-MachinePassword $Name)`" $Do `"$(Get-MachineFile $Name)`" $More"
    $ask.UseShellExecute = $false
    $ask.RedirectStandardOutput = $true
    $question = [Diagnostics.Process]::Start($ask)
    if (-not $question.WaitForExit(60000)) { try { $question.Kill() } catch { }; return $false }
    $question.ExitCode -eq 0
}

# ---- Staff accounts ----------------------------------------------------------

# Sends a staff list to DC01, runs Update-Staff.ps1 there and brings back everything it said.
function Invoke-StaffScript ([string]$List, [switch]$Practice, [string]$LogFile = 'C:\Office\staff-log.csv') {
    # While a list is open in Excel, other programs can't always read it. A copy of it works every time.
    $copy = Join-Path $env:TEMP 'staff-list.csv'
    Copy-Item $List $copy
    Copy-ToWindows DC01 $copy 'C:\Office\staff.csv'
    Remove-Item $copy
    $arguments = @('C:\Office\staff.csv', '-LogFile', $LogFile) + $(if ($Practice) { '-Practice' })
    try { Invoke-OnWindows DC01 (Join-Path $office.Repo 'staff\Update-Staff.ps1') $arguments }
    finally { Save-FirstPasswords }      # also when something went wrong halfway
}

# Fetches the first passwords of new accounts, stores them encrypted on the laptop and deletes them on DC01.
function Save-FirstPasswords {
    $inside = 'C:\Office\first-passwords.csv'
    try { Invoke-VMrun fileExistsInGuest DC01 $inside -Inside | Out-Null } catch { return }      # nobody is new
    $file = Join-Path $office.PrivatePath 'first-passwords.csv'
    Copy-FromWindows DC01 $inside $file
    Import-Csv $file | ForEach-Object {
        ConvertTo-SecureString $_.Password -AsPlainText -Force | Export-Clixml (Join-Path $office.PrivatePath "$($_.Account)-password.xml")
    }
    Remove-Item $file
    Invoke-VMrun deleteFileInGuest DC01 $inside -Inside | Out-Null
}

# ---- The backup ----------------------------------------------------------------

# What DC01 knows about its two copies. ConvertFrom-StringData would read a \ as a sign of its own, so that is doubled first.
function Get-BackupState {
    (Invoke-OnWindows DC01 (Join-Path $office.Repo 'backup\Get-BackupState.ps1') -Folder 'C:\Office\Backup') -join "`n" -replace '\\', '\\' | ConvertFrom-StringData
}

# The tests use the scripts that are on the machines. If the project has a newer version, they must not call the old one good.
function Assert-BackupIsCurrent {
    $text = [IO.File]::ReadAllText((Join-Path $office.Repo 'backup\keep-copy.sh')).Replace("`r", '').TrimEnd() + "`n"
    $keep = -join ([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($text)) | ForEach-Object { $_.ToString('X2') })
    $good = (Get-BackupState).Script -eq (Get-FileHash (Join-Path $office.Repo 'backup\Start-Backup.ps1')).Hash -and
        "$(Invoke-OnLinux 'sha256sum /usr/local/sbin/keep-copy')".Split(' ')[0] -eq $keep
    if (-not $good) { throw 'The backup scripts on DC01 or LX01 are not the ones in this project. Run .\scripts\10-Set-Backup.ps1 first.' }
}

# If DC01 was off at 21:00, it makes its backup some minutes after the next start. Windows can't restore anything during
# that time, and switching DC01 off would cut the backup off. So the scripts wait for it.
function Test-BackupRunning { (Invoke-OnWindows DC01 (Join-Path $office.Repo 'backup\Get-BackupState.ps1') '-IsRunning') -contains 'yes' }
function Wait-OfficeBackup {
    if (-not (Test-BackupRunning)) { return }
    Write-Note 'DC01 is making its backup right now. That takes about three minutes, so this waits for it.'
    Wait-Until 'That backup is done' 60 { Start-Sleep -Seconds 5; -not (Test-BackupRunning) }
}

# Starts the nightly task now, waits until it is done and shows how both copies went. Ends with an error if one failed.
function Start-OfficeBackup {
    Write-Step 'Making a backup now'
    Wait-OfficeBackup
    $before = [int](Get-BackupState).Lines
    Invoke-OnWindows DC01 (Join-Path $office.Repo 'backup\Get-BackupState.ps1') '-Start' -Folder 'C:\Office\Backup'
    Wait-Until 'The backup has run' 60 { Start-Sleep -Seconds 5; $script:state = Get-BackupState; $state.Running -eq 'no' -and [int]$state.Lines -ge $before + 2 }
    foreach ($copy in 'Disk', 'LX01') {
        if ($state.$copy -eq 'good') { Write-Good "${copy}: $($state."${copy}Detail"), in $($state."${copy}Minutes") minutes" } else { Write-Bad "${copy}: $($state.$copy)" }
    }
    if ($state.Disk -ne 'good' -or $state.LX01 -ne 'good') { throw 'The backup is not complete.' }
}

# ---- The Monday report ----------------------------------------------------------

# Asks every machine how it is. A machine that is off or gives no answer comes back as $null, so the report can say so.
function Get-OfficeState {
    $answers = @{}
    foreach ($name in 'LX01', 'DC01', 'PC01') {
        $answers[$name] = $null
        if (-not (Test-MachineRunning $name)) { Write-Bad "$name is off"; continue }
        try {
            if ($name -eq 'LX01') {
                $said = (Invoke-OnLinuxAsRoot ([IO.File]::ReadAllText((Join-Path $office.Repo 'monday\get-linux-state.sh')))) -join "`n" | ConvertFrom-StringData
                $all  = [int]$said.UPDATES; $security = [int]$said.SECURITY
                $answers[$name] = [pscustomobject]@{
                    Problems = @(if ($said.LIST -ne 'fresh') { 'updates: Ubuntu could not fetch the newest list' })
                    Updates  = @(for ($n = 0; $n -lt $all; $n++) { [pscustomobject]@{ Title = ''; Security = $n -lt $security; Optional = $false; Since = '' } })
                    Restart  = $said.RESTART -eq 'yes'
                    Trial    = -1      # Ubuntu has no trial
                    Held     = [int]$said.HELD
                    Disks    = @(foreach ($part in 'ROOT', 'BOOT') { [pscustomobject]@{ Name = $(if ($part -eq 'ROOT') { 'Its disk' } else { 'The part with the start-up files' }); SizeGB = [double]$said."${part}SIZE"; FreeGB = [double]$said."${part}FREE" } })
                    Copies   = [pscustomobject]@{ Number = [int]$said.COPIES; Hours = [int]$said.COPYHOURS; MB = [int]$said.COPYMB }
                }
            }
            else {
                $line = Invoke-OnWindows $name (Join-Path $office.Repo 'monday\Get-WindowsState.ps1') | Where-Object { $_ -like 'JSON *' }
                $answers[$name] = $line.Substring(5) | ConvertFrom-Json | Add-Member Copies $null -PassThru      # only LX01 keeps those
            }
            Write-Good "$name answered"
        }
        catch { Write-Bad "$name gave no answer: $($_.Exception.Message -replace '\s+', ' ')" }
    }
    $answers
}

# ---- The five faults --------------------------------------------------------------

# Causes, checks or repairs one fault. A check gives back STATE (works or broken) and SEEN (what was found).
function Invoke-Fault ([string]$Fault, [string]$Do) {
    $folder = Join-Path $office.Repo 'faults'
    $where  = (Import-PowerShellDataFile "$folder\faults.psd1")[$Fault].$Do
    switch ($where) {
        'ticket' {
            Add-PC01ToDomain
            Invoke-OnWindows DC01 "$folder\on-DC01.ps1" 2, Repair | Out-Null      # puts PC01's account back in its drawer, if it was moved
            Wait-Until 'PC01 is back' 10 { try { (Invoke-Fault 2 Check).STATE -eq 'works' } catch { $false } }
            # One more start while DC01 is in reach. Without it PC01 hung for minutes, twice, when fault 4 came straight after this.
            Restart-Machine PC01
            Wait-Until 'PC01 has started once more' 10 { try { (Invoke-Fault 2 Check).STATE -eq 'works' } catch { $false } }
        }
        'staff'  {
            # Practise first. A real change that is waiting has to go through 6-Update-Staff.ps1, so that it lands in the log.
            $list = Join-Path $office.Repo 'staff\staff.csv'
            if (@(Invoke-StaffScript $list -Practice) -match '^  \.\.  ' -notmatch ' junjie\.lim ') { throw 'Other changes in the staff list are waiting as well. Run .\scripts\6-Update-Staff.ps1. It does those and repairs this too.' }
            Invoke-StaffScript $list -LogFile 'C:\Office\staff-log-fault.csv' | Out-Null      # keeps the exercise out of the real log
        }
        'both'   { foreach ($name in 'PC01', 'DC01') { Invoke-OnWindows $name "$folder\on-$name.ps1" $Fault, $Do | Out-Null } }
        default  {
            $said = Invoke-OnWindows $where "$folder\on-$where.ps1" $Fault, $Do
            if ("$Do $Fault" -eq 'Break 4') { Restart-Machine PC01; Wait-Until 'PC01 has restarted' 10 { Test-WindowsReady PC01 } }
            if ($Do -eq 'Check') {
                $answer = @{}
                foreach ($line in $said -match '^(STATE|SEEN)=') { $key, $value = $line -split '=', 2; $answer[$key] = $value }
                if ($Fault -eq 2 -and $where -eq 'PC01' -and $answer.STATE -eq 'works') {
                    # The rest of this one is on DC01: is PC01's account in the right drawer?
                    $more = Invoke-OnWindows DC01 "$folder\on-DC01.ps1" 2, Check
                    if ($more -contains 'STATE=broken') { $answer.STATE = 'broken'; $answer.SEEN += ". $(@($more -match '^SEEN=') -replace '^SEEN=')" }
                }
                $answer
            }
        }
    }
}

# Lets PC01 join the domain with a ticket from DC01, also when it was a member before. PC01 restarts for it.
function Add-PC01ToDomain {
    $inside = Join-Path $office.Repo 'setup\domain'
    Show-Answers (Invoke-OnWindows DC01 "$inside\write-ticket.ps1")
    $ticket = Join-Path $office.PrivatePath 'ticket.txt'
    Copy-FromWindows DC01 'C:\Office\ticket.txt' $ticket
    Invoke-VMrun deleteFileInGuest DC01 'C:\Office\ticket.txt' -Inside | Out-Null
    Copy-ToWindows PC01 $ticket 'C:\Office\ticket.txt'
    Remove-Item $ticket
    Show-Answers (Invoke-OnWindows PC01 "$inside\use-ticket.ps1")
    Restart-Machine PC01
}
