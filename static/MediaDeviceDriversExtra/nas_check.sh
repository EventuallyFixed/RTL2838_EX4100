#!/bin/sh
# Run on the NAS (over SSH, with the DVB stick plugged in). Read-only: it changes nothing.
#   sh nas_check.sh > nas_report.txt 2>&1
echo '== firmware / model'; cat /etc/version; echo; cat /usr/local/modules/files/model; echo
echo '== kernel'; uname -a; cat /proc/version; getconf PAGESIZE
echo '== vermagic of a stock module'
for f in /usr/local/modules/driver/*.ko; do tr '\0' '\n' < "$f" | grep -a '^vermagic=' && break; done
echo '== stock modules'; ls /usr/local/modules/driver/
echo '== loaded modules'; lsmod
echo '== USB devices (vendor:product name)'
for d in /sys/bus/usb/devices/*; do
    [ -f "$d/idVendor" ] && echo "$(cat $d/idVendor):$(cat $d/idProduct) $(cat $d/manufacturer 2>/dev/null) $(cat $d/product 2>/dev/null)"
done
echo '== existing DVB support'; ls -lR /dev/dvb 2>&1; find / -xdev \( -name 'dvb*.ko' -o -name 'rtl28*.ko' \) 2>/dev/null
find /mnt/HD/*/Nas_Prog -name '*.ko' 2>/dev/null
echo '== kernel config'
if [ -f /proc/config.gz ]; then
    echo 'available: also run  cp /proc/config.gz /mnt/HD/HD_a2/Public/nas.config.gz  and copy that file to static/dvb/local/'
else
    echo 'no /proc/config.gz'
fi
