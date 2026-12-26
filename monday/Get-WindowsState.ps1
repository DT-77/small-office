# Runs inside DC01 and PC01 for the Monday report. It only looks, and answers with one line of JSON.
# A question that could not be answered comes back as a problem, never as "nothing found".
$ErrorActionPreference = 'Stop'
$problems = @()
function Ask ([string]$What, [scriptblock]$Question) {
    try { & $Question } catch { $script:problems += "${What}: $($_.Exception.Message -replace '\s+', ' ')" }
}

$updates = @(Ask 'updates' {
    $found = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher().Search('IsInstalled=0 and IsHidden=0')
    if ($found.ResultCode -ne 2) { throw "Windows Update answered with code $($found.ResultCode)" }
    foreach ($one in $found.Updates) {
        $kinds = @($one.Categories | ForEach-Object Name)
        $safe  = [bool]($one.MsrcSeverity -or $kinds -contains 'Security Updates')
        @{
            Title    = $one.Title
            Security = $safe
            Optional = -not $safe -and ($one.Type -eq 2 -or $one.BrowseOnly)      # drivers and previews: nobody has to install those
            Since    = $one.LastDeploymentChangeTime.ToString('yyyy-MM-dd')
        }
    }
})

$disks = @(Ask 'disks' {
    if (Get-Volume | Where-Object { $_.DriveType -eq 'Fixed' -and $_.HealthStatus -ne 'Healthy' }) { throw 'Windows says that a disk is not healthy' }
    Get-Volume | Where-Object { $_.DriveType -eq 'Fixed' -and $_.Size -gt 5GB } | ForEach-Object {
        @{ Name = $(if ($_.DriveLetter) { "$($_.DriveLetter):" } else { $_.FileSystemLabel }); SizeGB = [math]::Round($_.Size / 1GB, 1); FreeGB = [math]::Round($_.SizeRemaining / 1GB, 1) }
    }
})

$trial = Ask 'trial' {
    $licence = Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL AND Name LIKE 'Windows%'" | Select-Object -First 1
    if (-not $licence) { throw 'Windows shows no licence' }
    if ($licence.Description -match 'TIMEBASED_EVAL') { [int][math]::Floor($licence.GracePeriodRemaining / 1440) } else { -1 }
}

# An update that somebody hid never shows up again, so count those too.
$hidden = Ask 'hidden updates' { (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher().Search('IsInstalled=0 and IsHidden=1').Updates.Count }

$answer = @{
    Machine  = $env:COMPUTERNAME
    Updates  = $updates
    Restart  = [bool](Ask 'restart' { (New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired })
    Disks    = $disks
    Trial    = $trial
    Held     = $hidden
}

# Only DC01 knows the accounts and the backup.
if ((Get-CimInstance Win32_ComputerSystem).DomainRole -ge 4) {
    $answer.Accounts = @(Ask 'accounts' {
        $place = "OU=Staff,OU=Kelip Lighting,$((Get-ADDomain).DistinguishedName)"
        # lastLogon is exact, but every domain controller keeps its own. This office has only one, so that is fine here.
        Get-ADUser -Filter 'Enabled -eq $true' -SearchBase $place -Properties lastLogon, whenCreated, Department | ForEach-Object {
            @{
                Name = $_.Name; Account = $_.SamAccountName; Department = $_.Department
                Made = $_.whenCreated.ToString('yyyy-MM-dd')
                Used = $(if ($_.lastLogon) { [datetime]::FromFileTime($_.lastLogon).ToString('yyyy-MM-dd') } else { '' })
            }
        }
    })
    $answer.Backup = Ask 'backup' {
        $state = @{}
        & C:\Office\Backup\Get-BackupState.ps1 | ForEach-Object { $key, $value = $_ -split '=', 2; $state[$key] = $value }
        $state
    }
}
$answer.Problems = $problems
'JSON ' + (ConvertTo-Json $answer -Depth 5 -Compress)
