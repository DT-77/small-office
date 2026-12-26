# The backup of Kelip Lighting. scripts\10-Set-Backup.ps1 puts these choices on DC01 and LX01.
# docs\backup-guide.md explains them.

@{
    Folder     = 'C:\Shares'     # every department folder on DC01. The copy on the disk always holds all of DC01, so also the accounts and the rules
    Time       = '21:00'         # every night. If DC01 is off then, it runs soon after the next start
    DiskGB     = 80              # DC01's second disk, for the first copy. It only takes the space it uses
    KeepOnDisk = 35              # how many backups stay on that disk
    KeepDays   = 35              # how many days LX01 keeps its copies. At least a month, because a break-in is often noticed late
    TooOld     = 26              # hours. An older last good backup means that a night was missed
}
