# Runs inside PC01 for the test of the Monday report. Fills the disk to 5% free, or empties it again.
# Windows only sets the space aside and writes nothing in it, so the disk of the laptop does not fill up.
param([string]$Part)
$file = 'C:\Office\full-disk-test.bin'
if ($Part -eq 'Make') {
    $disk = Get-Volume C
    & fsutil.exe file createnew $file ($disk.SizeRemaining - [long]($disk.Size * 0.05)) | Out-Null
}
else { Remove-Item $file -ErrorAction SilentlyContinue }
"FREE=$([math]::Floor(100 * (Get-Volume C).SizeRemaining / (Get-Volume C).Size))"
