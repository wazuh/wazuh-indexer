#!/bin/bash
# Picks the CTI API the package workflow downloads the snapshots from and prints
# its URL to stdout (wazuh/wazuh-indexer#2199): the production API when
# USE_PRODUCTION_CTI is "true", the pre-release one otherwise. Fails if the
# repository variable of the chosen API is not set.
#
# Env: USE_PRODUCTION_CTI  "true" or "false" (defaults to false)
#      CTI_API_URL_PRE     pre-release CTI API URL (repository variable)
#      CTI_API_URL_PRO     production CTI API URL (repository variable)

set -euo pipefail

case "${USE_PRODUCTION_CTI:-false}" in
true) name=CTI_API_URL_PRO ;;
false) name=CTI_API_URL_PRE ;;
*)
    echo "::error::USE_PRODUCTION_CTI must be 'true' or 'false', got '${USE_PRODUCTION_CTI}'" >&2
    exit 1
    ;;
esac

url="${!name:-}"
if [ -z "$url" ]; then
    echo "::error::The repository variable ${name} is not set; the CTI snapshots cannot be downloaded" >&2
    exit 1
fi

echo "Downloading the CTI snapshots from ${url} (${name})" >&2
echo "$url"
