#!/bin/sh
. "$1/helpers.sh" "$0" "$1" "$2"

log "Moving files from: ${APP_UPLOAD_PATH} to: ${APPS_PATH}"
mv -f "${APP_UPLOAD_PATH}" "${APPS_PATH}"
