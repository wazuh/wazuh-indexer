#!/bin/bash

# This script installs and starts a single Wazuh indexer node of a 5.x or later release, the
# way its installation guide describes: the package creates the root CA, the node and admin
# certificates and the passwords itself, and ships a working single-node opensearch.yml, so
# nothing is downloaded or written besides the package.
#
# For additional information, please refer to the Wazuh documentation:
#   - https://documentation.wazuh.com/current/installation-guide/wazuh-indexer/index.html
#
# Usage: indexer_node_install.sh [version]
#
# Arguments:
# - version        [required] The version of Wazuh to install (e.g., 5.0.0). Must be 5.0.0 or later.
#
# Note: Ensure that you have the necessary permissions to execute this script,
#       and that you have `curl` installed on your system.

if [ -z "$1" ]; then
    echo "Error: Version argument is required."
    exit 1
fi

# Source shared retry utility
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib/retry.sh"

VERSION="$1"
MAJOR_VERSION=$(printf '%s' "$VERSION" | sed -E 's/^v?([0-9]+).*/\1/')

if ! [[ "$MAJOR_VERSION" =~ ^[0-9]+$ ]]; then
  echo "Error: Unable to extract major version from '$VERSION'."
  exit 1
fi

if [ "$MAJOR_VERSION" -lt 5 ]; then
  echo "Error: '$VERSION' is not supported. This script installs 5.0.0 or later."
  exit 1
fi

REPOSITORY_URL="https://packages.wazuh.com/production/${MAJOR_VERSION}.x"

# =====
# Install the package
# =====
if command -v apt-get &> /dev/null; then
    retry 3 10 apt-get install -y debconf adduser procps
    retry 3 10 apt-get install -y gnupg apt-transport-https
    retry 3 5 bash -c 'set -o pipefail; curl -fsSL --connect-timeout 10 --max-time 60 https://packages.wazuh.com/key/GPG-KEY-WAZUH | gpg --no-default-keyring --keyring gnupg-ring:/usr/share/keyrings/wazuh.gpg --import && chmod 644 /usr/share/keyrings/wazuh.gpg'
    echo "deb [signed-by=/usr/share/keyrings/wazuh.gpg] ${REPOSITORY_URL}/apt/ stable main" | tee -a /etc/apt/sources.list.d/wazuh.list
    retry 3 10 apt-get update
    retry 3 10 apt-get -y install wazuh-indexer=$1-1
else
  if ! rpm -qa | grep coreutils; then
    retry 3 10 yum install coreutils -y
  fi

  retry 3 5 rpm --import https://packages.wazuh.com/key/GPG-KEY-WAZUH
  echo -e '[wazuh]\ngpgcheck=1\ngpgkey=https://packages.wazuh.com/key/GPG-KEY-WAZUH\nenabled=1\nname=EL-$releasever - Wazuh\nbaseurl='"$REPOSITORY_URL"'/yum/\nprotect=1' | tee /etc/yum.repos.d/wazuh.repo

  retry 3 10 yum -y install wazuh-indexer-$1-1

fi

# =====
# Reload systemd daemon and start the service
# =====
if command -v systemctl &> /dev/null; then
    systemctl daemon-reload
    systemctl enable wazuh-indexer
    systemctl start wazuh-indexer
else
    chkconfig --add wazuh-indexer
    service wazuh-indexer start
fi


# =====
# Initialize indexer security
# =====
/usr/share/wazuh-indexer/bin/indexer-security-init.sh
