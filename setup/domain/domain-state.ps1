# Runs inside DC01 and PC01. Says in one word what this machine is to the domain.

$computer = Get-CimInstance Win32_ComputerSystem
if ($computer.DomainRole -ge 4) { 'controller' }
elseif (-not $computer.PartOfDomain) { 'none' }
elseif (Test-ComputerSecureChannel -ErrorAction SilentlyContinue) { 'member' }
else { 'stranger' }      # it joined once, but the domain controller does not recognise it (yet)
