# Runs on LX01 as root. Makes a USB stick with one text file on it. It is a file that VMware can plug into PC01.
stick=/tmp/stick.img
folder=$(mktemp -d)
rm -f $stick
truncate -s 64M $stick
mkfs.vfat -n STICK $stick > /dev/null
mount -o loop $stick $folder
echo 'If you can read this, sticks are not blocked.' > $folder/hello.txt
umount $folder
rmdir $folder
chmod a+r $stick
