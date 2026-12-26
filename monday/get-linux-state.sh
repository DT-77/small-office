# Runs on LX01 as root for the Monday report. It only looks, and answers with a few KEY=value lines.
# Without --error-on=any, apt reports success even when it could not reach Ubuntu at all.
if apt-get update -qq --error-on=any > /dev/null 2>&1; then echo 'LIST=fresh'; else echo 'LIST=old'; fi
# A dry run of the upgrade. Unlike the plain list, it leaves out updates that Ubuntu is still holding back for us.
dry=$(apt-get -s -o Debug::NoLocking=true dist-upgrade)
echo "UPDATES=$(grep -c '^Inst ' <<< "$dry" || true)"
echo "SECURITY=$(grep '^Inst ' <<< "$dry" | grep -c -- '-security' || true)"
echo "HELD=$(apt-mark showhold | wc -l)"      # somebody told Ubuntu to leave these alone
echo "RESTART=$(if [ -e /var/run/reboot-required ]; then echo yes; else echo no; fi)"
# LX01 looks at its own copies. What DC01 says about them is not enough, because DC01 could be wrong or taken over.
newest=$(ls -1 /srv/office-backup/shares-*.tar 2>/dev/null | sort | tail -1)
if [ -n "$newest" ]; then
    echo "COPYHOURS=$((($(date +%s) - $(stat -c %Y "$newest")) / 3600))"
    echo "COPYMB=$(($(stat -c %s "$newest") / 1048576))"
else echo 'COPYHOURS=-1'; echo 'COPYMB=0'; fi
echo "COPIES=$(ls -1 /srv/office-backup/shares-*.tar 2>/dev/null | wc -l)"
room() { df --output=size,avail -BM "$1" | tail -1 | awk -v n="$2" '{ gsub("M",""); printf "%sSIZE=%.2f\n%sFREE=%.2f\n", n, $1/1024, n, $2/1024 }'; }
room / ROOT
room /boot BOOT      # start-up files. When this part is full, updates fail
