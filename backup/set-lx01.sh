# Runs on LX01 as root. Makes the place for the second copy, and one door to it. A second run changes nothing.
id office-backup > /dev/null 2>&1 || useradd --system --create-home --home-dir /srv/office-backup --shell /bin/bash office-backup
install -d -m 700 -o office-backup -g office-backup /srv/office-backup
install -d -m 755 /etc/office-backup
echo '{{KEEP_DAYS}}' > /etc/office-backup/keep-days
cat > /usr/local/sbin/keep-copy <<'SCRIPT'
{{KEEP_COPY}}
SCRIPT
chmod 755 /usr/local/sbin/keep-copy
# The key of DC01 can do one thing only: hand in a copy. "restrict" takes everything else away, and "from" means
# that the key is worthless on any other machine. The list belongs to root, so the account can't change it.
echo 'from="{{DC01}}",restrict,command="/usr/local/sbin/keep-copy" {{KEY}}' > /etc/office-backup/keys
chmod 644 /etc/office-backup/keys
cat > /etc/ssh/sshd_config.d/60-office-backup.conf <<'CONF'
Match User office-backup
    AuthorizedKeysFile /etc/office-backup/keys
    PasswordAuthentication no
CONF
sshd -t
systemctl reload ssh
echo '  OK  LX01 takes copies from DC01, and gives nothing back'
