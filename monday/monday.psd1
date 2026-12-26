# When does the Monday report speak up? scripts\13-Monday-Report.ps1 reads this file.
# docs\monday-guide.md explains the choices.

@{
    DiskSoonPercent = 20      # less free space than this: plan something this week
    DiskNowPercent  = 10      # less than this: do it today
    TooOld          = 26      # hours. An older backup means that a night was missed. backup\backup.psd1 has the same number
    LateDays        = 14      # a security update that has been out for longer than this is late
    UnusedDays      = 45      # an account that nobody has used for this long gets a question
    TrialDays       = 30      # say so when a Windows trial has this many days left or fewer
}
