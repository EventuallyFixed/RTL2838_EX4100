#!/bin/sh
# Describes the installed TV/Media Device Drivers app. Read-only. Run as root on the NAS:
#   sh mdd_check.sh > mdd_report.txt 2>&1
D=/mnt/HD/HD_a2/Nas_Prog/MediaDeviceDrivers

echo '== files'; ls -lR "$D"
echo '== package details and scripts'
for f in "$D"/apkg.rc "$D"/apkg.xml "$D"/*.sh "$D"/*.txt "$D"/*version* "$D"/*README*; do
    [ -f "$f" ] && { echo "--- $f"; cat "$f"; echo; }
done
echo '== module details'
for f in "$D"/*/*.ko; do
    echo "--- ${f#$D/}"
    tr '\0' '\n' < "$f" | grep -aE '^(vermagic|depends|version|srcversion)='
done
echo '== media source version'
for f in "$D"/linuxtv/mc.ko "$D"/linuxtv/videodev.ko "$D"/linuxtv/dvb-core.ko; do
    echo "--- ${f#$D/}"
    tr '\0' '\n' < "$f" | grep -aE '[0-9a-f]{40}|git patches|media_build|backport'
done
dmesg | grep -iE 'media stack|git patches|backport|[0-9a-f]{40}'
echo '== is I2C regmap built into the kernel?'
grep -E ' (__devm_regmap_init_i2c|__regmap_init_i2c)' /proc/kallsyms
