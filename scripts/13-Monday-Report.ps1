#Requires -Version 5.1

<#
.SYNOPSIS
    Asks all three machines how they are, and puts the answers on one page.
.DESCRIPTION
    Missing updates, full disks, unused accounts and failed backups. What has to be done comes first.
    It only looks and changes nothing. A machine that gives no answer is shown as a problem, not left out.
    When it speaks up is set in monday\monday.psd1. The page is saved in results\monday.
.PARAMETER Quiet
    Don't open the page in the browser.
.EXAMPLE
    .\scripts\13-Monday-Report.ps1
#>
[CmdletBinding()]
param([switch]$Quiet)

. "$PSScriptRoot\lib\Office.ps1"
$office = Get-Office
. (Join-Path $office.Repo 'monday\Judge.ps1')

Write-Step 'Asking the machines'
$answers = Get-OfficeState
$items   = @(Get-Judgement $answers (Import-PowerShellDataFile (Join-Path $office.Repo 'monday\monday.psd1')))

foreach ($level in 'now', 'soon', 'fine') {
    foreach ($item in $items | Where-Object Level -eq $level) {
        $line = "$($item.Machine)  $($item.Topic): $($item.Found)"
        if ($level -eq 'fine') { Write-Good $line } else { Write-Bad "$line. $($item.Do)" }
    }
}

$now    = Get-Date
$folder = New-Item -ItemType Directory -Force (Join-Path $office.Repo 'results\monday')
$page   = Join-Path $folder "$($now.ToString('yyyy-MM-dd-HHmm')).html"
[IO.File]::WriteAllText($page, (ConvertTo-Page $items $office.Company $now))
Write-Step "Saved: $page"
if (-not $Quiet) { Invoke-Item $page }
