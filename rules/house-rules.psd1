# The house rules of Kelip Lighting. scripts\8-Set-House-Rules.ps1 turns them into Group Policy.
# Change a rule here, never on a PC. docs\rules-guide.md explains how, and where the numbers come from.

@{
    # For every account.
    Passwords = @{
        MinimumLength   = 14
        MixedCharacters = 1      # 1 is on: three of capitals, small letters, digits and signs, and never your own name
        OldOnesRefused  = 24     # nobody can go back to one of their last 24 passwords
        KeepForDays     = 1      # or else 24 quick changes in a row would bring the old one back
        ExpireAfterDays = -1     # -1 is never
        WrongGuesses    = 3      # the third wrong guess locks the account
        LockedMinutes   = 15     # then it opens again by itself
    }

    # For every staff PC.
    LogOn = @{
        LockScreenAfterMinutes = 5      # without anyone touching the mouse or the keyboard
        RememberLastPeople     = 1      # who can still log on while DC01 can't be reached. Windows normally remembers 10
    }

    # For every staff PC: sticks, external drives, phones and discs. Mice and keyboards always work.
    UsbStorage = @{
        Blocked = 1              # 1 is blocked, 0 is allowed
    }

    # For every staff PC. The firewall refuses everything that isn't on this list. Exceptions that a program
    # makes on the PC itself don't count, and what is on the list only works from inside the office.
    Firewall = @{
        LetIn = @(
            @{ DisplayName = 'Office: answer pings'; Protocol = 'ICMPv4'; IcmpType = 8 }
        )
    }
}
