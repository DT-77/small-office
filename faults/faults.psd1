# The five faults. What a member of staff says is all that scripts\16-Break-Something.ps1 shows.
# The rest is for scripts\17-Test-Faults.ps1. Proof is what a check has to find, so that the right thing is broken. Looking here spoils the exercise.

@{
    '1' = @{ Who = 'Priya, Sales';      Says = 'No website opens on my PC. Our shared folder still works.';                                  Break = 'DC01'; Check = 'PC01'; Repair = 'DC01'; Proof = 'website name: no' }
    '2' = @{ Who = 'Marcus, Management'; Says = 'I sat down at a different PC and can''t log on. It says something about a trust relationship.'; Break = 'DC01'; Check = 'PC01'; Repair = 'ticket'; Proof = 'its secret is wrong' }
    '3' = @{ Who = 'Jun Jie, Design';    Says = 'Since this morning I can''t open the Design folder. My colleagues can.';                      Break = 'DC01'; Check = 'DC01'; Repair = 'staff'; Proof = 'Groups of [\w.]+: Domain Users\. ' }
    '4' = @{ Who = 'Clara, Sales';       Says = 'Somebody restarted this PC, and now I can''t log on. It says that my domain isn''t available.';         Break = 'PC01'; Check = 'PC01'; Repair = 'PC01'; Proof = 'code 1311' }
    '5' = @{ Who = 'Hafiz, Sales';       Says = 'My account is locked. You opened it ten minutes ago, and it is locked again.';                Break = 'PC01'; Check = 'DC01'; Repair = 'both'; Proof = 'locked: True' }
}
