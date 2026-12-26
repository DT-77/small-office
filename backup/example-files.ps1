# Runs inside DC01. Puts made-up files in every department folder that is still empty, so that there is something to lose.
$ErrorActionPreference = 'Stop'
$office = Import-PowerShellDataFile C:\Office\office.psd1
$kinds  = @{
    Management = 'Meeting notes', 'Budget plan'
    Sales      = 'Quotation', 'Customer visit'
    Design     = 'Lamp drawing', 'Lighting plan'
    Warehouse  = 'Stock count', 'Delivery note'
    Finance    = 'Invoice', 'Expense claim'
}
$dice = New-Object Random 20
foreach ($department in $office.Departments) {
    $folder = "C:\Shares\$department"
    if (Get-ChildItem $folder -Recurse -File -Force | Select-Object -First 1) { continue }
    foreach ($kind in $kinds[$department]) {
        $place = New-Item -ItemType Directory -Force "$folder\$kind"
        foreach ($number in 1..20) {
            $lines = 1..$dice.Next(20, 400) | ForEach-Object { "Line ${_}: $($dice.Next(1, 9999)) (made up for a practice office)" }
            Set-Content "$place\$kind $('{0:000}' -f $number).txt" (@("$($office.Company), $department", "$kind $number", '') + $lines)
        }
    }
    "  OK  $department has 40 made-up files"
}
