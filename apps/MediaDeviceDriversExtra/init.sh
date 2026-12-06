#!/bin/sh
. "$1/helpers.sh" "$0" "$1"

mkdir -p ${APP_WEB_PATH}
ln -sf ${APP_PATH}/web/* ${APP_WEB_PATH} >> ${LOG} 2>&1
