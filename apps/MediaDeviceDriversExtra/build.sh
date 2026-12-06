#!/bin/bash
. '../build_helpers.sh'

# Kernel modules fit one kernel only, so this is built for the EX4100 alone (see static/MediaDeviceDriversExtra)
if models_wanted WDMyCloudEX4100; then
    STATIC_VERSION=$(cat "${REPO_PATH}/packages/static/${APP_NAME}/latest" 2>/dev/null)
    STATIC_PATH="${REPO_PATH}/packages/static/${APP_NAME}/${STATIC_VERSION}/amd64"

    if [ -z "${STATIC_VERSION}" ] || [ ! -f "${STATIC_PATH}/modules/load_order" ]; then
        abort "kernel modules not found in: ${STATIC_PATH} (run: ./build_static.sh ${APP_NAME} amd64)"
    fi

    mkdir -p modules binaries
    cp "${STATIC_PATH}"/modules/* modules/
    cp -r "${STATIC_PATH}"/binaries/* binaries/

    build WDMyCloudEX4100 armhf

    rm -rf modules binaries
fi

# Cleanup
. '../build_helpers.sh'
