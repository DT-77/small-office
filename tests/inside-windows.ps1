# Runs inside DC01 and PC01. Writes one line for each question, such as "LX01=yes".
param([string]$Machines, [string]$Domain, [string]$HomeAddress)

function Ask ([string]$Question, [scriptblock]$Try) {
    $yes = try { [bool](& $Try) } catch { $false }
    "$Question=$(if ($yes) { 'yes' } else { 'no' })"
}

$wrongNames = 0
@(
    foreach ($machine in $Machines.Split(',')) {
        $name, $address = $machine.Split(':')
        Ask $name { Test-Connection $address -Count 1 -Quiet }
        $found = try { (Resolve-DnsName "$name.$Domain" -Type A -ErrorAction Stop).IPAddress } catch { '' }
        if ($found -ne $address) { $wrongNames++ }
    }
    Ask 'Names'    { $wrongNames -eq 0 }
    Ask 'Internet' { (Invoke-WebRequest 'http://www.msftconnecttest.com/connecttest.txt' -UseBasicParsing -TimeoutSec 10).Content -eq 'Microsoft Connect Test' }
    Ask 'Home'     { Test-Connection $HomeAddress -Count 1 -Quiet }

    $windows = Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL AND Name LIKE 'Windows%'"
    "Version=$((Get-CimInstance Win32_OperatingSystem).Caption)"
    "TrialDays=$([math]::Floor($windows.GracePeriodRemaining / 1440))"
)
