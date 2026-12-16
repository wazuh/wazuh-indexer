#!/bin/bash
# Verifies that a 5.x package correctly refuses upgrade from a 4.x installation.
# Asserts: the upgrade command fails, the block banner is present in output,
# and the installed package version is unchanged after the attempt.
#
# Required env:
#   PACKAGE_MANAGER   — "rpm" or "deb"
#   PACKAGE_NAME      — filename of the 5.x package under /artifacts/dist/
#   PREVIOUS_VERSION  — the 4.x version to install first, from https://packages.wazuh.com/4.x/

set -euo pipefail

: "${PACKAGE_MANAGER:?PACKAGE_MANAGER is required (rpm or deb)}"
: "${PACKAGE_NAME:?PACKAGE_NAME is required}"
: "${PREVIOUS_VERSION:?PREVIOUS_VERSION is required}"

source "$(dirname "$0")/../lib/retry.sh"

# The 4.x package is only installed, not configured or started: the block is checked by the
# package manager and the 5.x package's pre-install script, which only read the installed version.
case "$PACKAGE_MANAGER" in
    rpm)
        retry 3 5 rpm --import https://packages.wazuh.com/key/GPG-KEY-WAZUH
        echo -e '[wazuh]\ngpgcheck=1\ngpgkey=https://packages.wazuh.com/key/GPG-KEY-WAZUH\nenabled=1\nname=EL-$releasever - Wazuh\nbaseurl=https://packages.wazuh.com/4.x/yum/\nprotect=1' | tee /etc/yum.repos.d/wazuh.repo
        retry 3 10 yum -y install "wazuh-indexer-${PREVIOUS_VERSION}-1"
        ;;
    deb)
        export DEBIAN_FRONTEND=noninteractive
        retry 3 10 apt-get install -y debconf adduser procps gnupg apt-transport-https
        retry 3 5 bash -c 'set -o pipefail; curl -fsSL --connect-timeout 10 --max-time 60 https://packages.wazuh.com/key/GPG-KEY-WAZUH | gpg --no-default-keyring --keyring gnupg-ring:/usr/share/keyrings/wazuh.gpg --import && chmod 644 /usr/share/keyrings/wazuh.gpg'
        echo "deb [signed-by=/usr/share/keyrings/wazuh.gpg] https://packages.wazuh.com/4.x/apt/ stable main" | tee -a /etc/apt/sources.list.d/wazuh.list
        retry 3 10 apt-get update
        retry 3 10 apt-get -y install "wazuh-indexer=${PREVIOUS_VERSION}-1"
        ;;
    *)
        echo "ERROR: unknown PACKAGE_MANAGER '${PACKAGE_MANAGER}' — expected 'rpm' or 'deb'" >&2
        exit 1
        ;;
esac

case "$PACKAGE_MANAGER" in
    rpm)
        installed_before=$(rpm -q wazuh-indexer)
        echo "Installed before upgrade: $installed_before"

        set +e
        out=$(yum localinstall "/artifacts/dist/${PACKAGE_NAME}" -y 2>&1)
        rc=$?
        set -e
        ;;
    deb)
        # Install declared dependencies on the host first.
        bash "$(dirname "$0")/install_package_dependencies.sh" \
            "/artifacts/dist/${PACKAGE_NAME}" || true

        installed_before=$(dpkg-query -W -f='${Version}' wazuh-indexer)
        echo "Installed before upgrade: wazuh-indexer=$installed_before"

        set +e
        out=$(dpkg -i --force-confnew "/artifacts/dist/${PACKAGE_NAME}" 2>&1)
        rc=$?
        set -e
        ;;
    *)
        echo "ERROR: unknown PACKAGE_MANAGER '${PACKAGE_MANAGER}' — expected 'rpm' or 'deb'" >&2
        exit 1
        ;;
esac

echo "$out"

if [ "$rc" -eq 0 ]; then
    echo "ERROR: upgrade unexpectedly succeeded" >&2; exit 1
fi
# Search the captured output with here-strings, not `echo "$out" | grep -q`: grep -q exits on the
# first match, which can kill the echo with SIGPIPE before it writes the rest, and pipefail then
# fails the check although the banner is there.
if ! grep -qF "Upgrade from Wazuh indexer versions prior to 5.x is not supported" <<< "$out"; then
    echo "ERROR: expected block banner not found in output" >&2; exit 1
fi
if ! grep -qF "Detected installed version:" <<< "$out"; then
    echo "ERROR: expected block banner not found in output" >&2; exit 1
fi

case "$PACKAGE_MANAGER" in
    rpm) installed_after=$(rpm -q wazuh-indexer) ;;
    deb) installed_after=$(dpkg-query -W -f='${Version}' wazuh-indexer) ;;
esac

if [ "$installed_before" != "$installed_after" ]; then
    echo "ERROR: package state changed (before=$installed_before after=$installed_after)" >&2; exit 1
fi

echo "OK: 5.x package correctly refused upgrade from $installed_after"
