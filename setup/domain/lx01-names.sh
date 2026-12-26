# Runs inside LX01 as root. From now on DC01 is in charge of the office names.
# $1 is the domain, $2 the address of DC01 and $3 the address of LX01 itself.

# 1. Forget the old list. LX01 keeps only its own name.
cat > /etc/hosts << END
127.0.0.1 localhost
$3 lx01.$1 lx01
END

# 2. Ask DC01 about the office, and only about that. The ~ is what limits it. Without it, LX01 and DC01
#    could keep asking each other about a name that neither of them knows.
folder=/etc/systemd/network/10-netplan-ens192.network.d
mkdir -p $folder
cat > $folder/office-names.conf << END
[Network]
DNS=$2
Domains=~$1
END
networkctl reload
