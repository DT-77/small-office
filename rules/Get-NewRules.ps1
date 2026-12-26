# Runs inside DC01 and PC01. Fetches the house rules now, and says if this machine really has them.
# Without this, DC01 does it by itself every five minutes, and a PC within two hours.

$ErrorActionPreference = 'Stop'
$start = Get-Date
$said  = gpupdate.exe /target:computer /force | Out-String
if ($LASTEXITCODE -ne 0) { throw "Could not fetch the rules. $said" }

# gpupdate says "completed successfully" even when a part of the rules was not taken over. The event log is honest:
# there that part has number 6016 or 7016. DC01 does this on purpose in the first six minutes after it starts.
$refused = Get-WinEvent -ErrorAction SilentlyContinue -FilterHashtable @{
    LogName = 'Microsoft-Windows-GroupPolicy/Operational'; Id = 6016, 7016; StartTime = $start
}
"HasRules=$(if ($refused) { 'no' } else { 'yes' })"

# The screen lock only counts from the next start, and nobody should lose their work because of that.
"Person=$((Get-CimInstance Win32_ComputerSystem).UserName -replace '^.*\\')"
