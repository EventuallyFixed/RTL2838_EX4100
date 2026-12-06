#!/bin/bash

# Builds MediaDeviceDriversExtra's modules for the EX4100: everything TV/Media Device Drivers loads (taken from a copy of
# that app made on the NAS), plus Realtek RTL28xxU DVB-T modules built here from the same media source (src/, Linux
# commit e30cc79cc80f, which the driver app records) and checked against the app's modules.
#
# Files in static/MediaDeviceDriversExtra/local/ (see the README):
#   mdd.tar.gz     required: a copy of the NAS's MediaDeviceDrivers folder
#   gpl.tar.gz     WD's GPL source archive for the EX4100, firmware VERSION below
#   nas.config     optional: a kernel config to use instead of the .config in WD's source

set -e
set -o pipefail

APP=MediaDeviceDriversExtra
# The WD firmware version, and the date in WD's GPL file name: both must match the NAS (see /etc/version)
VERSION=5.33.103
GPL_DATE=20260401
GPL_URL="https://download.wdc.com/gpl/WDMyCloud_EX4100_GPL_v${VERSION}_${GPL_DATE}.tar.gz"

CHECKS_OWN_OUTPUTS=yes

HERE="$(cd "$(dirname "$0")" && pwd)"
LOCAL="${HERE}/local"
BUILD_PATH="${BUILD_PATH:-/build}"
OUTPUT_PATH="${OUTPUT_PATH:-/data/packages/static/${APP}/${VERSION}/amd64}"
CROSS="${CROSS-arm-linux-gnueabi-}"
STRIP="${STRIP:-${CROSS}strip}"
NM="${NM:-${CROSS}nm}"

# What TV/Media Device Drivers loads, in its order (its media-driver-funcs.sh), then the Realtek modules
CORE_MODULES='soundcore snd snd-timer snd-pcm i2c-mux frame_vector dma-fence reservation dma-buf'
MEDIA_MODULES='mc videodev videobuf-core videobuf-vmalloc tveeprom videobuf2-common videobuf2-memops videobuf2-vmalloc
  dvb-core videobuf2-dvb videobuf2-v4l2 rc-core mceusb cx2341x cx25840 si2157 si2168 lgdt3306a a8293 ts2020 m88ds3103
  mxl692 em28xx em28xx-alsa cx231xx cx231xx-alsa cx231xx-dvb em28xx-dvb'
NEW_MODULES='dvb_usb_v2 rtl2830 rtl2832 mn88472 mn88473 e4000 fc0012 fc0013 fc2580 r820t tua9001 mt2060 qt1010 mxl5005s
  dvb-usb-rtl28xxu'

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

norm() {
    echo "${1//-/_}"
}

fetch_source() {
    [ -z "${KDIR}" ] || return 0

    local gpl="${LOCAL}/gpl.tar.gz"

    if [ ! -f "${gpl}" ]; then
        gpl="${BUILD_PATH}/gpl.tar.gz"
        wget -nv "${GPL_URL}" -O "${gpl}" || fail "download failed: ${GPL_URL} (save WD's archive as static/${APP}/local/gpl.tar.gz)"
    fi

    local member
    member="$(tar -tzf "${gpl}" | grep -E '(^|/)kernel/linux-[^/]*\.tar\.(gz|xz|bz2)$' | head -n 1)" \
        || fail "no kernel/linux-*.tar.* inside ${gpl}"
    tar -xzf "${gpl}" -C "${BUILD_PATH}" "${member}"
    mkdir -p "${BUILD_PATH}/linux"
    tar -xf "${BUILD_PATH}/${member}" -C "${BUILD_PATH}/linux" --strip-components=1
    KDIR="${BUILD_PATH}/linux"
}

kmake() {
    # shellcheck disable=SC2086
    make -C "${KDIR}" ARCH=arm CROSS_COMPILE="${CROSS}" KCFLAGS="-DWD_CUSTOMIZE ${EXTRA_KCFLAGS}" \
        KBUILD_BUILD_USER=kman KBUILD_BUILD_HOST=kmachine ${KMAKE_EXTRA} "$@"
}

exports() {
    "${NM}" "$@" | sed -n 's/^.* __ksymtab_//p'
}

run() {
    local work="${BUILD_PATH}/work" mdd="${BUILD_PATH}/mdd"
    rm -rf "${work}" "${mdd}"
    mkdir -p "${work}" "${mdd}"

    [ -f "${LOCAL}/mdd.tar.gz" ] || fail "static/${APP}/local/mdd.tar.gz is missing"
    tar -xzf "${LOCAL}/mdd.tar.gz" -C "${mdd}" --no-same-owner
    local root
    root="$(dirname "$(dirname "$(find "${mdd}" -path '*/linuxtv/dvb-core.ko' | head -n 1)")")"
    [ -d "${root}/linuxtv" ] || fail "mdd.tar.gz isn't a copy of the MediaDeviceDrivers folder (no linuxtv/dvb-core.ko)"

    local vermagic
    vermagic="$(modinfo -F vermagic "${root}/linuxtv/dvb-core.ko")"

    # 1. WD's kernel, as WD configured it
    fetch_source
    [ -f "${LOCAL}/nas.config" ] && cp "${LOCAL}/nas.config" "${KDIR}/.config"
    [ -f "${KDIR}/.config" ] || fail "no .config in WD's source: save one as static/${APP}/local/nas.config"

    cp "${KDIR}/.config" "${work}/config.wd"
    kmake olddefconfig
    local changed
    changed="$(diff <(grep '^CONFIG_' "${work}/config.wd" | sort) <(grep '^CONFIG_' "${KDIR}/.config" | sort) || true)"
    [ -z "${changed}" ] || [ -n "${ALLOW_CONFIG_DRIFT}" ] \
        || fail "this source doesn't match its kernel config (is it the EX4100's, for ${VERSION}?):
${changed}"

    # The kernel's name must be the NAS's (4.14.22-armada-18.09.3)
    local wanted="${vermagic%% *}" got
    got="$(kmake -s kernelrelease)"

    if [ "${got}" != "${wanted}" ]; then
        export LOCALVERSION="${wanted#"${got}"}"
        [ "$(kmake -s kernelrelease)" = "${wanted}" ] || fail "the kernel source is ${got}, the NAS runs ${wanted}"
    fi

    [ -n "${SKIP_KERNEL}" ] || kmake -j"$(nproc)" vmlinux modules
    [ -f "${KDIR}/Module.symvers" ] || fail "the kernel build produced no Module.symvers"

    # 2. The Realtek modules
    rm -rf "${BUILD_PATH}/src"
    cp -r "${HERE}/src" "${BUILD_PATH}/src"
    kmake -j"$(nproc)" M="${BUILD_PATH}/src" modules

    # 3. Safety checks
    local ko name
    for name in ${NEW_MODULES}; do
        ko="${BUILD_PATH}/src/${name}.ko"
        [ -f "${ko}" ] || ko="${BUILD_PATH}/src/$(norm "${name}" | tr _ -).ko"
        [ -f "${ko}" ] || ko="${BUILD_PATH}/src/$(norm "${name}").ko"
        [ -f "${ko}" ] || fail "${name} wasn't built"
        [ "$(modinfo -F vermagic "${ko}")" = "${vermagic}" ] \
            || fail "${name} is '$(modinfo -F vermagic "${ko}")', the app's modules are '${vermagic}'"
        cp "${ko}" "${work}/new_${name}.ko"
    done

    local all=() path
    for name in ${CORE_MODULES}; do
        path="${root}/core/${name}.ko"
        [ -f "${path}" ] || fail "mdd.tar.gz has no core/${name}.ko"
        all+=("${path}")
    done
    for name in ${MEDIA_MODULES}; do
        path="${root}/linuxtv/${name}.ko"
        # mceusb is not shipped in this version of the app
        [ -f "${path}" ] || { [ "${name}" = mceusb ] && continue; fail "mdd.tar.gz has no linuxtv/${name}.ko"; }
        all+=("${path}")
    done

    { awk '$3 == "vmlinux" { print $2 }' "${KDIR}/Module.symvers"
      exports "${all[@]}" "${work}"/new_*.ko; } | sort -u > "${work}/provided"
    "${NM}" -u "${all[@]}" "${work}"/new_*.ko | awk '$1 == "U" { print $2 }' | sort -u > "${work}/needed"
    local missing
    missing="$(comm -23 "${work}/needed" "${work}/provided")"
    [ -z "${missing}" ] || fail "nothing provides these symbols:
${missing}"

    mkdir -p "${work}/newdir"
    cp "${work}"/new_*.ko "${work}/newdir/"
    READELF="${READELF:-${CROSS}readelf}" python3 -I "${HERE}/abi_check.py" "${root}" "${work}/newdir" \
        || fail "these modules don't match the app's: loading them could crash the NAS"

    # 4. The package's files: every module once, with the order to load them in
    rm -rf "${OUTPUT_PATH}"
    mkdir -p "${OUTPUT_PATH}/modules" "${OUTPUT_PATH}/binaries/firmware"

    for path in "${all[@]}"; do
        cp "${path}" "${OUTPUT_PATH}/modules/"
    done
    for name in ${NEW_MODULES}; do
        cp "${work}/new_${name}.ko" "${OUTPUT_PATH}/modules/${name}.ko"
        "${STRIP}" --strip-debug "${OUTPUT_PATH}/modules/${name}.ko"
    done

    : > "${OUTPUT_PATH}/modules/load_order"
    for path in "${all[@]}"; do
        basename "${path}" .ko >> "${OUTPUT_PATH}/modules/load_order"
    done
    for name in ${NEW_MODULES}; do
        echo "${name}" >> "${OUTPUT_PATH}/modules/load_order"
    done

    # Every module's dependencies must be loaded before it
    local loaded=' ' dep
    while read -r name; do
        for dep in $(modinfo -F depends "${OUTPUT_PATH}/modules/${name}.ko" | tr ',' ' '); do
            case "${loaded}" in
                *" $(norm "${dep}") "*) ;;
                *) fail "${name} needs ${dep}, which isn't loaded before it" ;;
            esac
        done
        loaded="${loaded}$(norm "${name}") "
    done < "${OUTPUT_PATH}/modules/load_order"

    cp "${root}"/firmware/* "${OUTPUT_PATH}/binaries/firmware/"
    [ -f "${root}/bin/w_scan2" ] && cp "${root}/bin/w_scan2" "${OUTPUT_PATH}/binaries/"

    echo "${vermagic}" > "${OUTPUT_PATH}/modules/vermagic"
    printf '%s' "${VERSION}" > "${OUTPUT_PATH}/modules/firmware_version"
    printf '%s' "${VERSION}" > "$(dirname "$(dirname "${OUTPUT_PATH}")")/latest"

    echo "Built $(wc -l < "${OUTPUT_PATH}/modules/load_order") modules, in load order:"
    tr '\n' ' ' < "${OUTPUT_PATH}/modules/load_order"; echo

    chown -R "${HOST_IDS:-1000:1000}" "${OUTPUT_PATH}" 2>/dev/null || true
}

run
