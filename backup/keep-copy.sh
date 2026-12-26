#!/bin/bash
# Runs on LX01 when DC01 hands in a copy. Whatever DC01 asks for, this is the only thing that happens.
# DC01 can't choose the name, so it can never write over an older copy.
set -euo pipefail
umask 077
folder=/srv/office-backup

# One copy at a time. Several at once would each count the same free space.
exec 9> $folder/.busy
flock -n 9 || { echo 'LX01 is still busy with another copy.'; exit 1; }

# Tidy up first, or a full disk would never get room again. Old copies go by age, but the last 7 always stay,
# so that a long holiday can't take the last good ones away.
rm -f $folder/.arriving.*
cd $folder
{ ls -1 shares-*.tar 2>/dev/null || true; } | sort -r | tail -n +8 | while read -r old; do
    if [ -n "$(find "$old" -mtime +"$(cat /etc/office-backup/keep-days)")" ]; then rm -f "$old" "$old.sha256"; fi
done

most=$((10 * 1024 * 1024 * 1024))      # LX01 is also the router, so a copy must never fill its disk
room=$(($(df --output=avail -B1 $folder | tail -1) - 5 * 1024 * 1024 * 1024))
if [ $room -lt $most ]; then most=$room; fi
if [ $most -le 0 ]; then echo 'LX01 has no room for another copy.'; exit 1; fi

part=$(mktemp $folder/.arriving.XXXXXX)
trap 'rm -f "$part"' EXIT
timeout 900 head -c $((most + 1)) > "$part"
size=$(stat -c %s "$part")
if [ $size -gt $most ]; then echo 'The copy is too big for LX01.'; exit 1; fi
# A plain tar file has the word "ustar" at a fixed place. A packed one could blow up while LX01 unpacks it.
if [ "$(dd if="$part" bs=1 skip=257 count=5 2>/dev/null)" != ustar ] || ! timeout 600 tar -tf "$part" > /dev/null 2>&1; then
    echo 'That was not a whole copy.'; exit 1
fi

name=shares-$(date +%Y%m%d-%H%M%S).tar
sum=$(sha256sum "$part" | cut -d ' ' -f 1)
mv -n "$part" "$folder/$name"
echo "$sum  $name" > "$folder/$name.sha256"
echo "${sum^^} $name"
