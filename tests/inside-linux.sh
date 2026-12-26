# Runs inside LX01. Prints one line for each question, such as "DC01=yes".
# $1 is the list of machines, $2 the domain and $3 an address on the home side.

ask() {
  question=$1; shift
  if "$@" > /dev/null 2>&1; then echo "$question=yes"; else echo "$question=no"; fi
}

names_are_right() {
  for machine in ${1//,/ }; do
    getent ahostsv4 "${machine%%:*}.$2" | grep -q "^${machine##*:} " || return 1
  done
}

for machine in ${1//,/ }; do
  ask "${machine%%:*}" ping -c 1 -W 2 "${machine##*:}"
done
ask Names    names_are_right "$1" "$2"
ask Internet curl --silent --fail --max-time 10 http://www.msftconnecttest.com/connecttest.txt
ask Home     ping -c 1 -W 2 "$3"
. /etc/os-release
echo "Version=$PRETTY_NAME"
