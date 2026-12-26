# Turns the answers of the machines into a list of things to do. It talks to no machine, so a test can feed it anything.
# Every item has: Level (now, soon or fine), Machine, Topic, Found and Do.

function Get-Judgement ([hashtable]$Answers, [hashtable]$Rules, [datetime]$Now = (Get-Date)) {
    function Item ($Level, $Machine, $Topic, $Found, $Do = '') { [pscustomobject]@{ Level = $Level; Machine = $Machine; Topic = $Topic; Found = $Found; Do = $Do } }

    foreach ($name in 'LX01', 'DC01', 'PC01') {
        $it = $Answers[$name]
        if (-not $it) { Item now $name 'Everything' 'No answer, so nothing is known about it' 'Find out if it is on'; continue }
        foreach ($problem in $it.Problems) { Item now $name 'Report' "Could not be checked: $problem" 'Look at this by hand' }

        # Updates
        if (-not ($it.Problems -match '^updates')) {
            $needed   = @($it.Updates | Where-Object { -not $_.Optional })
            $security = @($needed | Where-Object Security)
            $late     = @($security | Where-Object { $_.Since -and ($Now - [datetime]$_.Since).TotalDays -gt $Rules.LateDays })
            $numbers  = @($needed | ForEach-Object { if ($_.Title -match 'KB\d+') { $Matches[0] -replace '^KB2267602$', "KB2267602, Defender's list of viruses" } }) -join ', '
            $found    = "$($needed.Count) missing$(if ($numbers) { " ($numbers)" }), $($security.Count) of them for security"
            if ($late) { Item now $name 'Updates' "$found. $($late.Count) came out more than $($Rules.LateDays) days ago" 'Install them today' }
            elseif ($security) { Item now $name 'Updates' $found 'Install them' }
            elseif ($needed) { Item soon $name 'Updates' $found 'Install them this week' }
            else { Item fine $name 'Updates' 'None missing' }
        }
        if ($it.Restart) { Item now $name 'Updates' 'Waiting for a restart, so the last updates do not count yet' 'Restart it' }

        if ($it.Held) { Item soon $name 'Updates' "$($it.Held) are switched off by hand" 'Find out why, and switch them on again' }

        # Disks
        if (-not @($it.Disks).Count) { Item now $name 'Disk' 'It says that it has no disks' 'Look at this by hand' }
        foreach ($disk in $it.Disks) {
            $percent = [math]::Floor(100 * $disk.FreeGB / $disk.SizeGB)
            $found   = "$($disk.Name) has $percent% free ($($disk.FreeGB) of $($disk.SizeGB) GB)"
            if ($percent -lt $Rules.DiskNowPercent) { Item now $name 'Disk' $found 'Make room today' }
            elseif ($percent -lt $Rules.DiskSoonPercent) { Item soon $name 'Disk' $found 'Find out what is growing' }
            else { Item fine $name 'Disk' $found }
        }
        if ($null -ne $it.Trial -and $it.Trial -ge 0) {
            if ($it.Trial -eq 0) { Item now $name 'Windows trial' 'It has ended' 'Build it again' }
            elseif ($it.Trial -le $Rules.TrialDays) { Item soon $name 'Windows trial' "Ends in $($it.Trial) days" 'Finish, or build it again' }
            else { Item fine $name 'Windows trial' "$($it.Trial) days left" }
        }

        # LX01 looks for itself which copies it has.
        if ($it.Copies) {
            $found = "$($it.Copies.Number) copies of the folders, the newest is $($it.Copies.Hours) hours old ($($it.Copies.MB) MB)"
            if ($it.Copies.Hours -lt 0) { Item now $name 'Backup' 'There is no copy of the folders at all' 'Repair it and run the backup again' }
            elseif ($it.Copies.Hours -gt $Rules.TooOld) { Item now $name 'Backup' $found 'Repair it and run the backup again' }
            else { Item fine $name 'Backup' $found }
        }

        if ($name -ne 'DC01') { continue }

        # Accounts that nobody uses. An account that was never used counts from the day it was made.
        if (-not ($it.Problems -match '^accounts')) {
            $unused = @(foreach ($one in $it.Accounts) {
                $days = [math]::Floor(($Now - [datetime]$(if ($one.Used) { $one.Used } else { $one.Made })).TotalDays)
                if ($days -gt $Rules.UnusedDays) { "$($one.Name) ($(if ($one.Used) { "$days days ago" } else { 'never used' }))" }
            })
            if (-not @($it.Accounts).Count) { Item now $name 'Accounts' 'There are no open accounts at all' 'Look at this by hand' }
            elseif ($unused) { Item soon $name 'Accounts' "$($unused.Count) not used for more than $($Rules.UnusedDays) days: $($unused -join ', ')" 'Ask their manager, then lock the ones that nobody needs' }
            else { Item fine $name 'Accounts' "All $(@($it.Accounts).Count) open accounts are in use or new" }
        }

        # The two copies of the backup
        if (-not ($it.Problems -match '^backup')) {
            foreach ($copy in 'Disk', 'LX01') {
                $where = if ($copy -eq 'Disk') { "on DC01's second disk" } else { 'for LX01' }
                $state = $it.Backup.$copy
                if ($state -eq 'good') { Item fine $name 'Backup' "The copy $where is good (last: $($it.Backup."${copy}LastGood"))" }
                else { Item now $name 'Backup' "The copy ${where}: $(if ($state) { $state.TrimEnd('.', ' ') } else { 'nothing known' }). Last good one: $($it.Backup."${copy}LastGood")" 'Repair it and run the backup again' }
            }
        }
    }
}

function ConvertTo-Page ([object[]]$Items, [string]$Company, [datetime]$Now = (Get-Date)) {
    function Safe ([string]$Text) { [Net.WebUtility]::HtmlEncode($Text) }
    $todo  = @($Items | Where-Object Level -eq 'now') + @($Items | Where-Object Level -eq 'soon')
    $today = @($todo | Where-Object Level -eq 'now').Count
    $title = if (-not $todo) { 'Nothing to do' } else { "$today to do today, $($todo.Count - $today) this week" }
    $words = @{ now = 'Today'; soon = 'This week'; fine = 'Fine' }
    $row   = { "<tr class=`"$($_.Level)`"><td>$($words[$_.Level])</td><td>$(Safe $_.Machine)</td><td>$(Safe $_.Topic)</td><td>$(Safe $_.Found)</td><td>$(Safe $_.Do)</td></tr>" }
    $head  = '<tr><th>When</th><th>Machine</th><th>What</th><th>Found</th><th>Do</th></tr>'
@"
<!doctype html>
<html lang="en-GB">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Monday report, $($Now.ToString('d MMMM yyyy'))</title>
<style>
body { font: 16px/1.5 "Segoe UI", sans-serif; color: #1d2433; background: #fff; max-width: 60rem; margin: 2rem auto; padding: 0 1rem }
h1 { margin: 0; font-size: 1.7rem } h2 { font-size: 1.1rem; margin: 2rem 0 .5rem } p { margin: .2rem 0; color: #4a5468 }
table { border-collapse: collapse; width: 100% } th, td { text-align: left; vertical-align: top; padding: .5rem .6rem; border-bottom: 1px solid #dde2ea }
th { font-size: .85rem; color: #4a5468 } td:first-child { font-weight: 600; white-space: nowrap }
.now td:first-child { color: #b3261e } .soon td:first-child { color: #8a5300 } .fine td:first-child { color: #1b6e3c }
@media print { body { margin: 0; font-size: 12px } }
</style>
</head>
<body>
<h1>$(Safe $title)</h1>
<p>Monday report for $(Safe $Company), made on $($Now.ToString('dddd d MMMM yyyy, HH:mm'))</p>
$(if ($todo) { "<h2>To do</h2>`n<table>`n$head`n$(($todo | ForEach-Object $row) -join "`n")`n</table>" })
<h2>Checked and fine</h2>
<table>
$head
$((@($Items | Where-Object Level -eq 'fine') | ForEach-Object $row) -join "`n")
</table>
</body>
</html>
"@
}
