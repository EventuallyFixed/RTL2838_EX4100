#!/bin/sh
. "$1/helpers.sh" "$0" "$1"

# stop.sh has already run: the modules are unloaded unless something is using them, in which case the NAS needs a restart
rm -rf "${APP_PATH}"
