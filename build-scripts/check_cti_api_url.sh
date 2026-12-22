#!/bin/bash
# -----------------------------------------------------------------------------
#
# Description:
#   Checks that the CTI API the snapshots are downloaded from is the one the
#   Content Manager plugin talks to by default (wazuh/wazuh-indexer#2199): the
#   default value of plugins.content_manager.cti.api, the CTI_URL constant of
#   the plugin's PluginSettings.java.
#
#   The default is read from a wazuh-indexer-plugins checkout (-p), or from the
#   file the build stage of the builder recorded it in (-f), for a package stage
#   that has no checkout. Without -u, the default is printed instead of checked.
#
# Usage:
#   check_cti_api_url.sh (-p <plugins checkout> | -f <file>) [-u <url>]
#
# Arguments:
#   -p <plugins checkout>  Root of a wazuh-indexer-plugins checkout.
#   -f <file>              File holding the default, one line (artifacts/cti_api_url.txt).
#   -u <url>               URL the snapshots would be downloaded from. Fails unless it is
#                          the default; a trailing slash is ignored. Omitted: print the default.
#   -h                     Show this help message and exit.
#
# Exit Codes:
#   0   The URL is the default, or the default was printed
#   1   Mismatch, bad arguments, or the default could not be read
#
# -----------------------------------------------------------------------------

set -euo pipefail

SETTINGS_PATH="plugins/content-manager/src/main/java/com/wazuh/contentmanager/settings/PluginSettings.java"

PLUGINS_DIR=""
FILE=""
URL=""

usage() {
    echo "Usage: $(basename "$0") (-p <plugins checkout> | -f <file>) [-u <url>]"
    echo ""
    echo "Arguments:"
    echo -e "-p <plugins checkout>\tRoot of a wazuh-indexer-plugins checkout."
    echo -e "-f <file>\t\tFile holding the Content Manager's default CTI API URL, one line."
    echo -e "-u <url>\t\tFails unless <url> is the default (trailing slash ignored). Omitted: print the default."
    echo -e "-h\t\t\tPrint help."
}

while getopts ":p:f:u:h" arg; do
    case $arg in
    p) PLUGINS_DIR=$OPTARG ;;
    f) FILE=$OPTARG ;;
    u) URL=$OPTARG ;;
    h)
        usage
        exit 0
        ;;
    :)
        echo "Error: -${OPTARG} requires an argument" >&2
        usage >&2
        exit 1
        ;;
    ?)
        echo "Error: invalid option -${OPTARG}" >&2
        usage >&2
        exit 1
        ;;
    esac
done

if { [ -n "$PLUGINS_DIR" ] && [ -n "$FILE" ]; } || { [ -z "$PLUGINS_DIR" ] && [ -z "$FILE" ]; }; then
    echo "Error: exactly one of -p and -f is required." >&2
    usage >&2
    exit 1
fi

# Reads the CTI_URL constant of PluginSettings.java. Exactly one definition is
# expected: a renamed or duplicated constant fails the check instead of passing
# an empty URL.
default_from_source() {
    local settings="${PLUGINS_DIR}/${SETTINGS_PATH}"
    if [ ! -f "$settings" ]; then
        echo "Error: ${settings} not found; is -p a wazuh-indexer-plugins checkout?" >&2
        exit 1
    fi
    local matches count
    matches=$(grep -E -o 'String CTI_URL = "[^"]*"' "$settings" | sed -E 's/^String CTI_URL = "([^"]*)"$/\1/')
    count=$(printf '%s' "$matches" | grep -c . || true)
    if [ "$count" -ne 1 ] || [ -z "$matches" ]; then
        echo "Error: expected exactly one non-empty 'String CTI_URL = \"...\"' in ${settings}, found ${count}." >&2
        exit 1
    fi
    echo "$matches"
}

default_from_file() {
    if [ ! -f "$FILE" ]; then
        echo "Error: ${FILE} not found; the build stage records the default there." >&2
        exit 1
    fi
    local url
    url=$(head -n 1 "$FILE" | tr -d '[:space:]')
    if [ -z "$url" ]; then
        echo "Error: ${FILE} is empty; expected the Content Manager's default CTI API URL." >&2
        exit 1
    fi
    echo "$url"
}

if [ -n "$PLUGINS_DIR" ]; then
    DEFAULT=$(default_from_source)
else
    DEFAULT=$(default_from_file)
fi

if [ -z "$URL" ]; then
    echo "$DEFAULT"
    exit 0
fi

if [ "${URL%/}" != "${DEFAULT%/}" ]; then
    echo "Error: the CTI snapshots would be downloaded from ${URL}, but the Content Manager defaults to ${DEFAULT} (plugins.content_manager.cti.api)." >&2
    echo "       Build against the CTI API the plugin uses (use_production_cti in CI, CTI_API_URL locally), or change the plugin's default." >&2
    exit 1
fi

echo "CTI API URL ${URL} is the Content Manager's default."
