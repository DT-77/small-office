# Runs inside DC01 or PC01. Installs every missing update, except drivers, previews and updates that come with new
# licence terms. A person has to read those first. A driver or preview that is about security does count, as in the report.
$ErrorActionPreference = 'Stop'
$session = New-Object -ComObject Microsoft.Update.Session
$found   = $session.CreateUpdateSearcher().Search('IsInstalled=0 and IsHidden=0')
if ($found.ResultCode -ne 2) { throw "Windows Update answered with code $($found.ResultCode)." }
$list    = New-Object -ComObject Microsoft.Update.UpdateColl
$skipped = 0
foreach ($one in $found.Updates) {
    $safe = $one.MsrcSeverity -or @($one.Categories | ForEach-Object Name) -contains 'Security Updates'
    if (-not $safe -and ($one.Type -eq 2 -or $one.BrowseOnly)) { continue }
    if (-not $one.EulaAccepted) { "  NO  $($one.Title): it has licence terms that somebody has to accept first"; $skipped++; continue }
    $list.Add($one) | Out-Null
}
if (-not $list.Count) { if (-not $skipped) { '  OK  No updates are missing' }; "LEFT=$skipped"; 'DONE=yes'; "RESTART=$(if ((New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired) { 'yes' } else { 'no' })"; return }

$loader = $session.CreateUpdateDownloader(); $loader.Updates = $list
$loader.Download() | Out-Null
$ready = New-Object -ComObject Microsoft.Update.UpdateColl
foreach ($one in $list) { if ($one.IsDownloaded) { $ready.Add($one) | Out-Null } else { "  NO  $($one.Title): could not be fetched" } }
$left = $skipped + $list.Count - $ready.Count
if ($ready.Count) {
    $installer = $session.CreateUpdateInstaller(); $installer.Updates = $ready
    $result = $installer.Install()
    for ($n = 0; $n -lt $ready.Count; $n++) {
        $code = $result.GetUpdateResult($n).ResultCode       # 2 means that it worked
        if ($code -eq 2) { "  OK  $($ready.Item($n).Title)" } else { "  NO  $($ready.Item($n).Title): code $code"; $left++ }
    }
}
"LEFT=$left"
'DONE=no'
"RESTART=$(if ((New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired) { 'yes' } else { 'no' })"
