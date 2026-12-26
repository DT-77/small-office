#Requires -Version 5.1

<#
.SYNOPSIS
    Causes all five faults one after the other, and checks that each one can be seen and repaired.
.DESCRIPTION
    For each fault: it works before, it is broken afterwards, and it works again after the repair.
    A repair that only looks good would show here. The answers and times are saved in results\step-6.md.
.PARAMETER Fault
    Only try these, for example -Fault 3. Then nothing is saved, because results\step-6.md is about all five.
.EXAMPLE
    .\scripts\17-Test-Faults.ps1
#>
[CmdletBinding()]
param([ValidateRange(1, 5)][int[]]$Fault = 1..5)

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
$faults = Import-PowerShellDataFile (Join-Path $office.Repo 'faults\faults.psd1')
$memo   = Join-Path $office.PrivatePath 'fault.txt'      # if this test is cut off, 16-Break-Something.ps1 -Repair still knows what to do
if (Test-Path $memo) { throw 'A fault is still there. Run .\scripts\16-Break-Something.ps1 -Repair first.' }
foreach ($name in 'LX01', 'DC01', 'PC01') {
    if (-not (Test-MachineRunning $name)) { throw "$name is off. Run .\scripts\Start-Office.ps1 first." }
}
Wait-Until 'Everything is ready' 5 { (Test-LinuxReady) -and (Test-WindowsReady DC01) -and (Test-WindowsReady PC01) }

$table = @()
$seen  = @()
$right = 0
try {
    Set-StayAwake $true
    foreach ($number in $Fault) {
        $one = $faults["$number"]
        Write-Step "Fault ${number}: $($one.Who)"
        $before = Invoke-Fault $number Check
        $number | Set-Content $memo
        Invoke-Fault $number Break
        $broken = Invoke-Fault $number Check
        $clock  = [Diagnostics.Stopwatch]::StartNew()
        Invoke-Fault $number Repair
        $time   = '{0:m\:ss}' -f $clock.Elapsed
        $after  = Invoke-Fault $number Check
        if ($after.STATE -eq 'works') { Remove-Item $memo }
        # "Broken" is not enough. It has to be broken by what this fault does, and not by something else.
        $good   = "$($before.STATE), $($broken.STATE), $($after.STATE)" -eq 'works, broken, works' -and $broken.SEEN -match $one.Proof
        if ($good) { $right++; Write-Good "works, broken, works again. The repair took $time" } else { Write-Bad "$($before.STATE), $($broken.STATE), $($after.STATE). $($broken.SEEN)" }
        $table += "| $number | $($before.STATE) | $($broken.STATE) | $($after.STATE) | $time | $(if ($good) { 'yes' } else { '**no**' }) |"
        $seen  += "- **Fault $number, broken:** $($broken.SEEN)", "- **Fault $number, repaired:** $($after.SEEN)"
    }
}
catch {
    $reason = $_.Exception.Message -replace '\s+', ' '
    Write-Bad "The test stopped here: $reason"
    $table += "| $number | | The test stopped: $reason | | | **no** |"
}
finally { Set-StayAwake $false }

$wrong   = $right -ne $Fault.Count
$verdict = if ($wrong) { "Only $right of the $($Fault.Count) faults were seen and repaired." } else { "All $($Fault.Count) faults were seen and repaired." }
if ("$($Fault | Sort-Object -Unique)" -ne '1 2 3 4 5') { Write-Note 'Not saved, because this was not all five.' }
else { @(
    '# Step 6 test'
    ''
    "Run on $(Get-Date -Format 'd MMMM yyyy, HH:mm') with ``scripts\17-Test-Faults.ps1``. **$verdict**"
    ''
    'The time is that of the repair alone, by script. Finding the cause is not in it.'
    ''
    '| Fault | Before | Broken | Repaired | Time | Right? |'
    '|---|---|---|---|---|---|'
    $table
    ''
    '## What the machines said'
    ''
    $seen
) | Set-Content -Encoding ascii (Join-Path $office.Repo 'results\step-6.md') }
Write-Host "`n$verdict" -ForegroundColor $(if ($wrong) { 'Red' } else { 'Green' })
if ($wrong) { exit 1 }
