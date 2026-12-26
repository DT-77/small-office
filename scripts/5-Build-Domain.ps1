#Requires -Version 5.1

<#
.SYNOPSIS
    Makes DC01 the domain controller and lets PC01 join, so that staff can have accounts.
.DESCRIPTION
    1. Locks C:\Office on DC01 and PC01, because staff will soon be able to log on to PC01.
    2. Makes DC01 the domain controller and restarts it. This part can't be undone,
       except by going back to a saved point.
    3. Puts DC01 in charge of names, and makes a group and a shared folder for each department.
    4. Tells LX01 to ask DC01 about the office names.
    5. Lets PC01 join the domain with a ticket from DC01, so the admin password of the
       domain is never used on a staff computer.
    It takes about ten minutes. Whatever is done already is skipped, so you can run it again.
.EXAMPLE
    .\scripts\5-Build-Domain.ps1
#>
[CmdletBinding()]
param()

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
$inside = Join-Path $office.Repo 'setup\domain'      # the scripts that run inside the machines

Write-Step 'Is everything on?'
foreach ($name in 'LX01', 'DC01', 'PC01') {
    if (-not (Test-MachineRunning $name)) { throw "$name is off. Run .\scripts\Start-Office.ps1 first." }
    Wait-Until "$name is ready" 10 { if ($name -eq 'LX01') { Test-LinuxReady } else { Test-WindowsReady $name } }
}

# 1. Copy the settings in, and make sure that only admins can touch the folder with the scripts.
foreach ($name in 'DC01', 'PC01') {
    Write-Step "Getting $name ready"
    Copy-ToWindows $name (Join-Path $office.Repo 'office.psd1') 'C:\Office\office.psd1'
    Show-Answers (Invoke-OnWindows $name "$inside\prepare-windows.ps1")
}

# 2. The domain controller.
if ((Invoke-OnWindows DC01 "$inside\domain-state.ps1") -ne 'controller') {
    Write-Step 'Making DC01 the domain controller'
    Write-Note 'This takes about seven minutes. Nothing moves on the screen in the meantime.'
    # The repair password goes in as a file, which DC01 deletes as soon as it has read it.
    $file = Join-Path $office.PrivatePath 'repair.txt'
    Get-MachinePassword 'DC01-repair' | Set-Content -Encoding ascii $file
    Copy-ToWindows DC01 $file 'C:\Office\repair.txt'
    Remove-Item $file
    Show-Answers (Invoke-OnWindows DC01 "$inside\make-domain.ps1")
    Restart-Machine DC01
    Wait-Until 'DC01 restarted' 20 { Test-WindowsReady DC01 }
}

# 3. Names, groups and folders.
Write-Step "Filling $($office.Domain)"
Show-Answers (Invoke-OnWindows DC01 "$inside\fill-domain.ps1")

# 4. LX01 keeps the way out to the internet, but not the list of names.
Write-Step 'Telling LX01'
$script = [IO.File]::ReadAllText("$inside\lx01-names.sh")
Invoke-OnLinuxAsRoot "set -- '$($office.Domain)' '$($office.Machines.DC01.Address)' '$($office.Network.Router)'`n$script"
Write-Good 'LX01 asks DC01 about the office names'

# 5. PC01.
Write-Step 'Letting PC01 join'
$state = Invoke-OnWindows PC01 "$inside\domain-state.ps1"
if ($state -eq 'stranger') {
    throw 'PC01 and DC01 do not recognise each other any more. Take all three machines back to the same saved point.'
}
if ($state -eq 'none') { Add-PC01ToDomain }
Wait-Until 'PC01 is a member of the domain' 10 {
    (Test-WindowsReady PC01) -and (Invoke-OnWindows PC01 "$inside\domain-state.ps1") -eq 'member'
}

Write-Step 'The domain is ready. Next: .\scripts\6-Update-Staff.ps1 -Practice'
