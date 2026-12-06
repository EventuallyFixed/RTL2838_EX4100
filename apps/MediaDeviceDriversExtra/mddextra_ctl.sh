#!/bin/sh
# Loads and unloads the TV/Media Device Drivers modules and the Realtek ones:  mddextra_ctl.sh start | stop | status

APP_DIR="$(cd "$(dirname "$0")" && pwd)"
MODULES="${APP_DIR}/modules"
FIRMWARE="${APP_DIR}/binaries/firmware"
STOCK=/usr/local/modules/driver
# Left behind only if loading crashed the NAS, so that it isn't tried again at the next boot. On the data disk
MARKER="$(dirname "${APP_DIR}")/_MediaDeviceDriversExtra.loading"
STATE=/tmp/mddextra.loaded
LOG=/tmp/debug_apkg

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') MediaDeviceDriversExtra $*" | tee -a "${LOG}"
}

loaded() {
    grep -q "^$(echo "$1" | tr '-' '_') " /proc/modules
}

vermagic_of() {
    tr '\0' '\n' < "$1" | grep -a '^vermagic=' | head -n 1 | sed 's/^vermagic=//'
}

# The modules only fit the kernel and firmware they were built for
check_build() {
    built="$(cat "${MODULES}/vermagic")"

    for stock in "${STOCK}"/*.ko; do
        running="$(vermagic_of "${stock}")"
        [ -n "${running}" ] && break
    done

    if [ "${built}" != "${running}" ]; then
        log "not loading: built for '${built}' but the NAS's modules are '${running}'"
        return 1
    fi

    if [ "$(cat /etc/version)" != "$(cat "${MODULES}/firmware_version")" ]; then
        log "not loading: built for firmware $(cat "${MODULES}/firmware_version"), this is $(cat /etc/version)"
        return 1
    fi
}

make_nodes() {
    for sys in /sys/class/dvb/dvb*; do
        [ -f "${sys}/dev" ] || continue
        name="${sys##*/}"                      # e.g. dvb0.frontend0
        adapter="${name%%.*}"; adapter="${adapter#dvb}"
        node="/dev/dvb/adapter${adapter}/${name#*.}"
        [ -e "${node}" ] && continue
        mkdir -p "${node%/*}"
        mknod "${node}" c "$(cut -d: -f1 "${sys}/dev")" "$(cut -d: -f2 "${sys}/dev")"
        chmod 660 "${node}"
    done
}

start() {
    if [ -f "${MARKER}" ]; then
        log "not loading: a previous attempt never finished. Delete ${MARKER} to try again"
        return 1
    fi
    check_build || return 1

    # Another copy of the DVB core (TV/Media Device Drivers) can't share the kernel with this one
    if loaded dvb_core && [ ! -f "${STATE}" ]; then
        log "not loading: a DVB core is already loaded. Disable TV/Media Device Drivers first (then restart the NAS if this persists)"
        return 1
    fi

    mkdir -p /lib/firmware
    for fw in "${FIRMWARE}"/*; do
        [ -f "${fw}" ] && ln -sf "${fw}" /lib/firmware/ 2>/dev/null
    done
    [ -f "${APP_DIR}/binaries/w_scan2" ] && ln -sf "${APP_DIR}/binaries/w_scan2" /usr/bin/w_scan 2>/dev/null

    touch "${MARKER}" && sync
    result=0

    while read -r name; do
        loaded "${name}" && continue

        if ! insmod "${MODULES}/${name}.ko"; then
            log "failed to load ${name} (see: dmesg | tail)"
            result=1
            break
        fi
    done < "${MODULES}/load_order"

    touch "${STATE}"
    sleep 3
    rm -f "${MARKER}"
    make_nodes
    [ ${result} = 0 ] && log "loaded"

    return ${result}
}

stop() {
    result=0

    # Reverse order; modules that are in use (e.g. by a TV server) are left, never forced
    for name in $(sed '1!G;h;$!d' "${MODULES}/load_order"); do
        if loaded "${name}" && ! rmmod "$(echo "${name}" | tr '-' '_')" 2>/dev/null; then
            log "${name} is in use: stop your TV server first"
            result=1
            break
        fi
    done

    for fw in "${FIRMWARE}"/*; do
        [ "$(readlink "/lib/firmware/${fw##*/}" 2>/dev/null)" = "${fw}" ] && rm -f "/lib/firmware/${fw##*/}"
    done
    [ "$(readlink /usr/bin/w_scan 2>/dev/null)" = "${APP_DIR}/binaries/w_scan2" ] && rm -f /usr/bin/w_scan
    [ ${result} = 0 ] && rm -f "${STATE}"

    return ${result}
}

status() {
    while read -r name; do
        if loaded "${name}"; then echo "loaded      ${name}"; else echo "not loaded  ${name}"; fi
    done < "${MODULES}/load_order"
    ls -l /dev/dvb/adapter* 2>/dev/null || echo 'No DVB adapter found'
}

case "$1" in
    start) start ;;
    stop) stop ;;
    status) status ;;
    *) echo "Usage: $0 start|stop|status"; exit 1 ;;
esac
