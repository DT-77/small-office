#Requires -Version 5.1

<#
.SYNOPSIS
    Proves that the three machines can reach each other and the internet.
.DESCRIPTION
    Goes into each machine, asks the same questions from the inside and shows the answers as a table:
      LX01, DC01, PC01   does that machine answer a ping?
      Names              do the names of the three machines lead to the right addresses?
      Internet           does a web page open?
      Home               can it reach the laptop's side of LX01? Only LX01 itself may.
    The table is also saved in results\step-1.md. If any answer is wrong, the script ends with an error.
    Nothing is changed on the machines, so you can run it as often as you like.
.EXAMPLE
    .\scripts\4-Test-Office.ps1
#>
[CmdletBinding()]
param()

. "$PSScriptRoot\lib\Office.ps1"
$office    = Get-Office
$names     = 'LX01', 'DC01', 'PC01'
$questions = $names + 'Names', 'Internet', 'Home'

# Make sure each machine is on, and give it time if it has only just started.
Write-Step 'Is everything on?'
$ready = foreach ($name in $names) {
    if (-not (Test-Path (Get-MachineFile $name))) { Write-Bad "$name is not built yet"; continue }
    if (-not (Test-MachineRunning $name)) { Write-Bad "$name is off. Try .\scripts\Start-Office.ps1"; continue }
    Wait-Until "$name is ready" 5 { if ($name -eq 'LX01') { Test-LinuxReady } else { Test-WindowsReady $name } }
    $name
}
if ('LX01' -notin $ready) { throw 'Everything goes through LX01, so there is nothing to test without it.' }

# Ask each machine about the other two, and about the address that LX01 itself uses to get out.
$machines    = ($names | ForEach-Object { "${_}:$($office.Machines[$_].Address)" }) -join ','
$homeAddress = (Invoke-OnLinux 'ip -4 route show default').Split(' ')[2]
$answers     = @{ LX01 = @{}; DC01 = @{}; PC01 = @{} }
foreach ($name in $ready) {
    if ($name -eq 'LX01') {
        $script = [IO.File]::ReadAllText((Join-Path $office.Repo 'tests\inside-linux.sh')) -replace "`r", ''
        $lines  = Invoke-OnLinux "set -- '$machines' '$($office.Domain)' '$homeAddress'`n$script"
    }
    else {
        $lines  = Invoke-OnWindows $name (Join-Path $office.Repo 'tests\inside-windows.ps1') $machines, $office.Domain, $homeAddress
    }
    $answers[$name] = $lines -join "`n" | ConvertFrom-StringData
}

# Show the table. Everything should be yes, except that DC01 and PC01 must not reach the home side.
Write-Step 'Who can reach what'
Write-Host ("  {0,-8}" -f 'From') -NoNewline
$questions | ForEach-Object { Write-Host ('{0,-10}' -f $_) -NoNewline }
Write-Host
$wrong = 0
$table = foreach ($name in $names) {
    Write-Host ("  {0,-8}" -f $name) -NoNewline
    $cells = foreach ($question in $questions) {
        $answer = if ($answers[$name].ContainsKey($question)) { $answers[$name][$question] } else { '?' }
        $wanted = if ($question -eq 'Home' -and $name -ne 'LX01') { 'no' } else { 'yes' }
        $colour = if ($answer -eq $wanted) { 'Green' } else { 'Red'; $wrong++ }
        Write-Host ('{0,-10}' -f $answer) -ForegroundColor $colour -NoNewline
        $answer
    }
    Write-Host
    "| $name | $($cells -join ' | ') |"
}
$total   = $names.Count * $questions.Count
$verdict = if ($wrong) { "$wrong of the $total answers are wrong or missing." } else { "All $total answers are right." }

# Save it, so there is proof of what worked and when.
$systems = foreach ($name in $ready) {
    $days = if ($answers[$name].ContainsKey('TrialDays')) { "$($answers[$name].TrialDays) days" } else { 'no limit' }
    "| $name | $($office.Machines[$name].Address) | $($answers[$name].Version) | $days |"
}
New-Item -ItemType Directory -Force (Join-Path $office.Repo 'results') | Out-Null
@(
    '# Step 1 test'
    ''
    "Run on $(Get-Date -Format 'd MMMM yyyy, HH:mm') with ``scripts\4-Test-Office.ps1``. **$verdict**"
    ''
    "| From | $($questions -join ' | ') |"
    "|---$('|---' * $questions.Count)|"
    $table
    ''
    '- **Names:** the names of the three machines lead to the right addresses.'
    '- **Internet:** a web page opens.'
    "- **Home:** the laptop's side of LX01. Only LX01 may reach it. For DC01 and PC01, ""no"" is the right answer."
    ''
    '| Machine | Address | System | Trial left |'
    '|---|---|---|---|'
    $systems
) | Set-Content -Encoding ascii (Join-Path $office.Repo 'results\step-1.md')

Write-Step $verdict
if ($wrong) { exit 1 }
