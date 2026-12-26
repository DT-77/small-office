#Requires -Version 5.1

<#
.SYNOPSIS
    Proves that a new starter, a job change and a leaver work as they should.
.DESCRIPTION
    Takes one made-up person, called Test Person, through their whole time at the company. They start
    in Sales, move to Design and leave. After each change they try to log on at PC01, to look into the
    folder of every department and to save a file in it. Around each change the test also checks two rules:
      practice mode says what would happen, and changes nothing
      a second run finds nothing left to do, and changes nothing
    The answers are shown as a table and saved in results\step-2.md. If any answer is wrong, the
    script ends with an error.
    The test has its own list and its own log, and it deletes its test person at the end. It takes
    two to three minutes.
.EXAMPLE
    .\scripts\7-Test-Staff.ps1
#>
[CmdletBinding()]
param()

. "$PSScriptRoot\lib\Office.ps1"
$office    = Get-Office
$number    = 'T001'
$account   = 'test.person'
$password  = New-RandomPassword      # the one that Test Person chooses at the first log-on
$yesterday = (Get-Date).AddDays(-1).ToString('yyyy-MM-dd')
$moments   = @(
    @{ Name = 'New in Sales';    Job = 'Sales Executive';   Department = 'Sales';  LastDay = '';         Expect = 'NEW' }
    @{ Name = 'Moved to Design'; Job = 'Lighting Designer'; Department = 'Design'; LastDay = '';         Expect = 'MOVE' }
    @{ Name = 'Left';            Job = 'Lighting Designer'; Department = 'Design'; LastDay = $yesterday; Expect = 'LOCK' }
)
$questions = @('LogOn') + $office.Departments

# ---- Four small jobs that come back at every moment ----------------------------

# Runs the staff script with a list that holds only Test Person.
function Update-TestPerson ($Moment, [switch]$Practice) {
    $list = Join-Path $env:TEMP 'test-staff.csv'
    @(
        'Number,FirstName,LastName,JobTitle,Department,LastDay'
        "$number,Test,Person,$($Moment.Job),$($Moment.Department),$($Moment.LastDay)"
    ) | Set-Content -Encoding ascii $list
    Invoke-StaffScript $list -Practice:$Practice -LogFile 'C:\Office\test-log.csv'
}

# Asks DC01 what the accounts look like now. With -CleanUp it deletes Test Person first.
function Get-Accounts ([switch]$CleanUp) {
    $arguments = @($number) + $(if ($CleanUp) { '-CleanUp' })
    (Invoke-OnWindows DC01 (Join-Path $office.Repo 'tests\staff-on-dc01.ps1') $arguments) -join "`n" | ConvertFrom-StringData
}

# Lets Test Person log on at PC01 and try every folder.
function Get-TestPersonAnswers ([string[]]$Passwords) {
    $file = Join-Path $office.PrivatePath 'test-passwords.txt'
    $Passwords | Set-Content -Encoding ascii $file
    Copy-ToWindows PC01 $file 'C:\Office\test-passwords.txt'
    Remove-Item $file
    (Invoke-OnWindows PC01 (Join-Path $office.Repo 'tests\staff-on-pc01.ps1') $account) -join "`n" | ConvertFrom-StringData
}

# Remembers the answer to a rule. One wrong answer is enough to make it a no.
$rules = [ordered]@{}
function Add-Answer ([string]$Rule, [bool]$Right) {
    if (-not $Right) { $rules[$Rule] = 'no' } elseif (-not $rules.Contains($Rule)) { $rules[$Rule] = 'yes' }
}

# ---- The test ------------------------------------------------------------------

Write-Step 'Is everything on?'
foreach ($name in 'DC01', 'PC01') {
    if (-not (Test-MachineRunning $name)) { throw "$name is off. Run .\scripts\Start-Office.ps1 first." }
    Wait-Until "$name is ready" 5 { Test-WindowsReady $name }
}

Write-Step 'Following Test Person'
$before  = Get-Accounts -CleanUp      # an earlier test that was cut off can leave its person behind
$others  = $before.Others
$answers = @{}
try {
    foreach ($moment in $moments) {
        Write-Note "$($moment.Name) ..."
        $said = Update-TestPerson $moment -Practice
        $now  = Get-Accounts
        Add-Answer 'Practice mode says what would happen, and changes nothing' `
            ($said -match "^  \.\.  $($moment.Expect)\s+$account " -and $now.Everything -eq $before.Everything)

        Update-TestPerson $moment | Out-Null
        $passwords = if ($moment.Expect -eq 'NEW') { (Get-MachinePassword $account), $password } else { $password }
        $answers[$moment.Name] = Get-TestPersonAnswers $passwords
        if ($moment.Expect -eq 'NEW') {
            Add-Answer 'The first password only works to choose a new one' ($answers[$moment.Name].MustChange -eq 'yes')
        }

        $before = Get-Accounts
        $said   = Update-TestPerson $moment
        $now    = Get-Accounts
        Add-Answer 'A second run changes nothing' ($said -match '^Nothing to do' -and $now.Everything -eq $before.Everything)
        $before = $now
    }
    Add-Answer 'A leaver keeps a locked account, and their files are still there' ($now.Locked -eq 'yes' -and $now.Files -eq 'Design,Sales')
    Add-Answer "Nobody else's account was touched" ($now.Others -eq $others)
}
finally {
    Get-Accounts -CleanUp | Out-Null
    Remove-Item (Join-Path $office.PrivatePath "$account-password.xml") -ErrorAction SilentlyContinue
}

# ---- The answers ---------------------------------------------------------------

Write-Step 'What Test Person can do'
$heads = @('Log on') + $office.Departments
Write-Host ('  {0,-17}' -f '') -NoNewline
$heads | ForEach-Object { Write-Host ('{0,-12}' -f $_) -NoNewline }
Write-Host
$wrong = 0
$table = foreach ($moment in $moments) {
    Write-Host ('  {0,-17}' -f $moment.Name) -NoNewline
    $cells = foreach ($question in $questions) {
        $answer = if ($answers[$moment.Name].ContainsKey($question)) { $answers[$moment.Name][$question] } else { '?' }
        $wanted = if (-not $moment.LastDay -and $question -in 'LogOn', $moment.Department) { 'yes' } else { 'no' }
        $colour = if ($answer -eq $wanted) { 'Green' } else { 'Red'; $wrong++ }
        Write-Host ('{0,-12}' -f $answer) -ForegroundColor $colour -NoNewline
        $answer
    }
    Write-Host
    "| $($moment.Name) | $($cells -join ' | ') |"
}
Write-Step 'The rules'
foreach ($rule in $rules.Keys) {
    if ($rules[$rule] -eq 'yes') { Write-Good $rule } else { Write-Bad $rule; $wrong++ }
}
$total   = $moments.Count * $questions.Count + $rules.Count
$verdict = if ($wrong) { "Wrong or missing: $wrong of the $total answers." } else { "All $total answers are right." }

# Save it, so there is proof of what worked and when.
New-Item -ItemType Directory -Force (Join-Path $office.Repo 'results') | Out-Null
@(
    '# Step 2 test'
    ''
    "Run on $(Get-Date -Format 'd MMMM yyyy, HH:mm') with ``scripts\7-Test-Staff.ps1``. **$verdict**"
    ''
    'A made-up person starts in Sales, moves to Design and leaves. After each change they try to log on at PC01,'
    'to look into the folder of every department and to save a file in it.'
    ''
    "| Test Person | $($heads -join ' | ') |"
    "|---$('|---' * $heads.Count)|"
    $table
    ''
    '| Rule | True? |'
    '|---|---|'
    $rules.Keys | ForEach-Object { "| $_ | $($rules[$_]) |" }
) | Set-Content -Encoding ascii (Join-Path $office.Repo 'results\step-2.md')

Write-Step $verdict
if ($wrong) { exit 1 }
