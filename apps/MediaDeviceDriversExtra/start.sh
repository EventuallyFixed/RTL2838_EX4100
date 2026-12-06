#!/bin/sh
. "$1/helpers.sh" "$0" "$1"

sh "${APP_PATH}/mddextra_ctl.sh" start > /dev/null 2>&1
