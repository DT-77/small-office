# Runs inside DC01 once it is the domain controller. Adds the names, groups and shared folders of the office.
# It only makes what is missing, so it can run again at any time.

$ErrorActionPreference = 'Stop'
$office  = Import-PowerShellDataFile C:\Office\office.psd1
$address = $office.Machines.DC01.Address
$router  = $office.Network.Router

# After a restart, Active Directory needs a few minutes before it answers.
$clock = [Diagnostics.Stopwatch]::StartNew()
while (-not ($domain = try { Get-ADDomain } catch { $null })) {
    if ($clock.Elapsed.TotalMinutes -gt 10) { throw 'Active Directory did not start within 10 minutes.' }
    Start-Sleep -Seconds 5
}
'  OK  Active Directory answers'

# 1. Names. DC01 is in charge of its own domain and asks LX01 about the rest of the world.
$card = (Get-NetAdapter -Physical | Select-Object -First 1).ifIndex
Set-DnsClientServerAddress -InterfaceIndex $card -ServerAddresses $address
Set-DnsServerForwarder -IPAddress $router -UseRootHint $false
if (-not (Get-DnsServerZone | Where-Object { $_.IsReverseLookupZone -and -not $_.IsAutoCreated })) {
    # This one works the other way round: from an address back to a name.
    Add-DnsServerPrimaryZone -NetworkId $office.Network.Range -ReplicationScope Domain -DynamicUpdate Secure
}
# Windows machines add themselves. LX01 does not, so it is added here.
if (-not (Get-DnsServerResourceRecord -ZoneName $office.Domain -Name lx01 -RRType A -ErrorAction SilentlyContinue)) {
    Add-DnsServerResourceRecordA -ZoneName $office.Domain -Name lx01 -IPv4Address $router -CreatePtr
}
Register-DnsClient
"  OK  Names: DC01 answers for $($office.Domain) and asks LX01 for the rest"

# 2. Four drawers for the accounts. Active Directory calls them organisational units.
function Add-Drawer ([string]$Name, [string]$In) {
    if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$Name'" -SearchBase $In -SearchScope OneLevel)) {
        New-ADOrganizationalUnit $Name -Path $In
    }
}
$company = "OU=$($office.Company),$($domain.DistinguishedName)"
Add-Drawer $office.Company $domain.DistinguishedName
'Staff', 'Leavers', 'Groups', 'Computers' | ForEach-Object { Add-Drawer $_ $company }
'  OK  Drawers: Staff, Leavers, Groups, Computers'

# 3. One group and one shared folder for each department. Only the group can open the folder.
foreach ($department in $office.Departments) {
    if (-not (Get-ADGroup -Filter "Name -eq '$department'")) {
        New-ADGroup $department -GroupScope Global -Path "OU=Groups,$company" -Description "Can open \\dc01\$department"
    }
    $folder = "C:\Shares\$department"
    New-Item -ItemType Directory -Force $folder | Out-Null
    # M (modify) lets the team add, change and delete files, but not decide who else may open them.
    icacls.exe $folder /inheritance:r /grant:r 'SYSTEM:(OI)(CI)F' 'Administrators:(OI)(CI)F' "$($office.ShortName)\${department}:(OI)(CI)M" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Could not set who may open $folder." }
    if (-not (Get-SmbShare $department -ErrorAction SilentlyContinue)) {
        New-SmbShare $department -Path $folder -FullAccess 'Administrators' -ChangeAccess "$($office.ShortName)\$department" | Out-Null
    }
    "  OK  $department has a group and the folder \\dc01\$department"
}
