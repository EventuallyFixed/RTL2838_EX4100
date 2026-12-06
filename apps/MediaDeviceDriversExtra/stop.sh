#!/bin/sh
. "$1/helpers.sh" "$0" "$1"

sh "${APP_PATH}/mddextra_ctl.sh" stop >> ${LOG} 2>&1
