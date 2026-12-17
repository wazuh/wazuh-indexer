#!/bin/bash

set -ex

# Source shared retry utility
LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/lib" && pwd)"
source "${LIB_DIR}/retry.sh"

### The $TEST variable determines whether we include a minimalistic
### or the full set of OpenSearch plugins

TEST=${TEST:-false}

if ($TEST); then
    plugins=()
    internal_plugins=()
    wazuh_plugins=(
        "wazuh-indexer-security"
    )
else
    plugins=(
        "opensearch-job-scheduler"
        "opensearch-cross-cluster-replication"
        "opensearch-custom-codecs" # Provides the zstd/zstd_no_dict index codecs
        "geospatial"               # "opensearch-geospatial"
        "opensearch-index-management"
    )
    # Plugins built from this repository, installed from the local Maven repo
    # (published by ./gradlew publishToMavenLocal in build.sh)
    internal_plugins=(
        "workload-management"
    )
    wazuh_plugins=(
        "wazuh-indexer-security" # Fork of "opensearch-security"
        "wazuh-indexer-setup"
        "wazuh-indexer-alerting"
        "wazuh-indexer-security-analytics"
        "wazuh-indexer-content-manager"
        "wazuh-indexer-reports-scheduler"
        "wazuh-indexer-notifications-core"
        "wazuh-indexer-notifications"
    )
fi

# ====
# Usage
# ====
function usage() {
    echo "Usage: $0 [args]"
    echo ""
    echo "Arguments:"
    echo -e "-p PLATFORM\t[Optional] Platform, default is 'uname -s'."
    echo -e "-a ARCHITECTURE\t[Optional] Build architecture, default is 'uname -m'."
    echo -e "-d DISTRIBUTION\t[Optional] Distribution, default is 'tar'."
    echo -e "-r REVISION\t[Optional] Package revision, default is '0'."
    echo -e "-l PLUGINS_HASH\t[Optional] wazuh-indexer-plugins commit hash, default is '0'."
    echo -e "-e REPORTING_HASH\t[Optional] wazuh-indexer-reporting commit hash, default is '0'."
    echo -e "-s SECURITY_HASH\t[Optional] wazuh-indexer-security-analytics commit hash, default is '0'."
    echo -e "-n NOTIFICATIONS_HASH\t[Optional] wazuh-indexer-notifications commit hash, default is '0'."
    echo -e "-t ALERTING_HASH\t[Optional] wazuh-indexer-alerting commit hash, default is '0'."
    echo -e "-u SECURITY_PLUGIN_HASH\t[Optional] wazuh-indexer-security commit hash, default is '0'."
    echo -e "-o OUTPUT\t[Optional] Output path, default is 'artifacts'."
    echo -e "-h help"
}

# ====
# Parse arguments
# ====
function parse_args() {

    while getopts ":ho:p:a:d:r:l:e:s:n:t:u:" arg; do
        case $arg in
        h)
            usage
            exit 1
            ;;
        o)
            OUTPUT=$OPTARG
            ;;
        p)
            PLATFORM=$OPTARG
            ;;
        a)
            ARCHITECTURE=$OPTARG
            ;;
        d)
            DISTRIBUTION=$OPTARG
            ;;
        r)
            REVISION=$OPTARG
            ;;
        l)
            PLUGINS_HASH=$OPTARG
            ;;
        e)
            REPORTING_HASH=$OPTARG
            ;;
        s)
            SECURITY_HASH=$OPTARG
            ;;
        n)
            NOTIFICATIONS_HASH=$OPTARG
            ;;
        t)
            ALERTING_HASH=$OPTARG
            ;;
        u)
            SECURITY_PLUGIN_HASH=$OPTARG
            ;;
        :)
            echo "Error: -${OPTARG} requires an argument"
            usage
            exit 1
            ;;
        ?)
            echo "Invalid option: -${arg}"
            exit 1
            ;;
        esac
    done

    [ -z "$OUTPUT" ] && OUTPUT=artifacts

    # Assemble distribution artifact
    # see https://github.com/opensearch-project/OpenSearch/blob/main/settings.gradle#L34 for other distribution targets

    [ -z "$PLATFORM" ] && PLATFORM=$(uname -s | awk '{print tolower($0)}')
    [ -z "$ARCHITECTURE" ] && ARCHITECTURE=$(uname -m)
    [ -z "$DISTRIBUTION" ] && DISTRIBUTION="tar"
    [ -z "$REVISION" ] && REVISION="0"
    [ -z "$PLUGINS_HASH" ] && PLUGINS_HASH="0"
    [ -z "$REPORTING_HASH" ] && REPORTING_HASH="0"
    [ -z "$SECURITY_HASH" ] && SECURITY_HASH="0"
    [ -z "$NOTIFICATIONS_HASH" ] && NOTIFICATIONS_HASH="0"
    [ -z "$ALERTING_HASH" ] && ALERTING_HASH="0"
    [ -z "$SECURITY_PLUGIN_HASH" ] && SECURITY_PLUGIN_HASH="0"

    case $PLATFORM-$DISTRIBUTION-$ARCHITECTURE in
    linux-tar-x64 | darwin-tar-x64)
        PACKAGE="tar"
        EXT="tar.gz"
        TARGET="$PLATFORM-$PACKAGE"
        SUFFIX="$PLATFORM-x64"
        ;;
    linux-tar-arm64 | darwin-tar-arm64)
        PACKAGE="tar"
        EXT="tar.gz"
        TARGET="$PLATFORM-arm64-$PACKAGE"
        SUFFIX="$PLATFORM-arm64"
        ;;
    linux-deb-x64)
        PACKAGE="deb"
        EXT="deb"
        TARGET="deb"
        SUFFIX="amd64"
        ;;
    linux-deb-arm64)
        PACKAGE="deb"
        EXT="deb"
        TARGET="arm64-deb"
        SUFFIX="arm64"
        ;;
    linux-rpm-x64)
        PACKAGE="rpm"
        EXT="rpm"
        TARGET="rpm"
        SUFFIX="x86_64"
        ;;
    linux-rpm-arm64)
        PACKAGE="rpm"
        EXT="rpm"
        TARGET="arm64-rpm"
        SUFFIX="aarch64"
        ;;
    *)
        echo "Unsupported platform-distribution-architecture combination: $PLATFORM-$DISTRIBUTION-$ARCHITECTURE"
        exit 1
        ;;
    esac
}

# ====
# Remove a top-level entry from a security configuration file
#
# The entry spans from its key down to (but not including) the next line that
# starts at column zero, which is either the next key or a comment.
#
# The entry is required to be there. Every call removes a grant we have decided
# the product must not ship, so an entry that has already vanished is not a
# no-op to shrug at: upstream renamed or restructured it, and the grant may now
# live under a key this function no longer looks for. Fail the build instead of
# silently producing a package that still carries it.
# ====
function remove_security_entry() {
    local key="$1"
    local file="$2"

    if ! grep -q "^${key}:" "$file"; then
        echo "ERROR: no '${key}' entry found in ${file}."
        echo "       Upstream changed this file. Re-check where the grant went before releasing."
        exit 1
    fi

    awk -v key="^${key}:" '
        $0 ~ key { skip = 1; next }
        /^[^[:space:]]/ { skip = 0 }
        !skip
    ' "$file" >"${file}.tmp" && mv "${file}.tmp" "$file"

    if grep -q "^${key}:" "$file"; then
        echo "ERROR: failed to remove the '${key}' entry from ${file}"
        exit 1
    fi
}

# ====
# Replace an internal user's bcrypt hash with a credential placeholder
#
# ${NAME} names the environment variable that carries the password. It is not a
# valid bcrypt digest, which is what keeps the package free of a usable
# credential: until resolve-credentials.sh substitutes the digest, the account cannot be
# authenticated as, whatever is presented.
# ====
function set_security_hash_placeholder() {
    local key="$1"
    local var="$2"
    local file="$3"

    if ! grep -q "^${key}:" "$file"; then
        echo "ERROR: no '${key}' entry found in ${file}."
        echo "       Upstream changed this file. Re-check where the account went before releasing."
        exit 1
    fi

    awk -v key="^${key}:" -v var="$var" '
        $0 ~ key { inblock = 1; print; next }
        /^[^[:space:]]/ { inblock = 0 }
        inblock && /^[[:space:]]*hash:[[:space:]]/ {
            match($0, /^[[:space:]]*/)
            print substr($0, 1, RLENGTH) "hash: \"${" var "}\""
            replaced = 1
            next
        }
        { print }
        END { if (!replaced) exit 1 }
    ' "$file" >"${file}.tmp" || {
        rm -f "${file}.tmp"
        echo "ERROR: no 'hash' field found in the '${key}' entry of ${file}."
        echo "       Upstream changed this file. Re-check before releasing."
        exit 1
    }
    mv "${file}.tmp" "$file"

    if ! grep -qF "hash: \"\${${var}}\"" "$file"; then
        echo "ERROR: failed to set the hash placeholder for '${key}' in ${file}"
        exit 1
    fi
}

# ====
# Leave flushes out of the audit trail
#
# Operators flush a node right before stopping it, and every shard flush is an
# audited index event. The closing node cannot store those events, so the audit
# sink logs one ERROR per flushed shard on every stop. A flush carries nothing
# worth auditing. See https://github.com/wazuh/wazuh-indexer/issues/2094.
#
# audit.yml is a single nested map, so it cannot take an appended *.wazuh.yml
# block like the other security files: the upstream "ignore_requests: []" line
# is rewritten in place. Any other value there means upstream changed the file,
# and the build fails rather than ship an exclusion list nobody reviewed.
# ====
function exclude_flushes_from_audit() {
    local file="$1"
    local upstream='    ignore_requests: []'
    local wanted='    ignore_requests: ["indices:admin/flush*"]'

    if [ "$(grep -cxF "$upstream" "$file")" != "1" ]; then
        echo "ERROR: expected exactly one 'ignore_requests: []' line in ${file}."
        echo "       Upstream changed this file. Re-check the audit exclusions before releasing."
        exit 1
    fi

    awk -v upstream="$upstream" -v wanted="$wanted" '
        $0 == upstream {
            print "    # Flushes are not audited: the flush run before stopping a node would"
            print "    # queue events that the closing node can no longer store."
            print wanted
            next
        }
        { print }
    ' "$file" >"${file}.tmp" && mv "${file}.tmp" "$file"

    if ! grep -qxF "$wanted" "$file"; then
        echo "ERROR: failed to set ignore_requests in ${file}"
        exit 1
    fi
}

# ====
# Set up configuration files
# ====
function add_configuration_files() {
    # Add our settings to the configuration files
    cat "$PATH_CONF/security/roles.wazuh.yml" >>"$PATH_CONF/wazuh-indexer-security/roles.yml"
    cat "$PATH_CONF/security/roles_mapping.wazuh.yml" >>"$PATH_CONF/wazuh-indexer-security/roles_mapping.yml"
    cat "$PATH_CONF/security/internal_users.wazuh.yml" >>"$PATH_CONF/wazuh-indexer-security/internal_users.yml"
    cat "$PATH_CONF/security/action_groups.wazuh.yml" >>"$PATH_CONF/wazuh-indexer-security/action_groups.yml"

    # Deleting unused users.
    for user in anomalyadmin kibanaro logstash readall snapshotrestore; do
        remove_security_entry "$user" "$PATH_CONF/wazuh-indexer-security/internal_users.yml"
    done

    # internal_users.wazuh.yml already declares a hash placeholder for "wazuh-manager".
    set_security_hash_placeholder "admin" "WAZUH_INDEXER_ADMIN_PASSWORD" \
        "$PATH_CONF/wazuh-indexer-security/internal_users.yml"
    set_security_hash_placeholder "kibanaserver" "WAZUH_INDEXER_KIBANASERVER_PASSWORD" \
        "$PATH_CONF/wazuh-indexer-security/internal_users.yml"

    # Deleting unused role mappings
    for mapping in kibana_user readall logstash manage_snapshots own_index; do
        remove_security_entry "$mapping" "$PATH_CONF/wazuh-indexer-security/roles_mapping.yml"
    done

    # Disable multi-tenancy
    sed -i 's/#kibana:/kibana:/' "$PATH_CONF/wazuh-indexer-security/config.yml"
    sed -i 's/#multitenancy_enabled: true/  multitenancy_enabled: false/' "$PATH_CONF/wazuh-indexer-security/config.yml"

    exclude_flushes_from_audit "$PATH_CONF/wazuh-indexer-security/audit.yml"

    cp "$PATH_CONF/opensearch.prod.yml" "$PATH_CONF/opensearch.yml"

    rm -r "$PATH_CONF/security"
    rm "$PATH_CONF/opensearch.prod.yml"

    # Remove symbolic links and bat files
    find . -type l -exec rm -rf {} \;
    find . -name "*.bat" -exec rm -rf {} \;
}

# ====
# Remove unneeded files
# ====
function remove_unneeded_files() {
    rm "$PATH_PLUGINS/wazuh-indexer-security/tools/install_demo_configuration.sh"
}

# ====
# Add additional tools into packages
# ====
#
# The tools are built from the wazuh-installation-assistant sources on GitHub,
# so the package does not depend on a nightly being published for the version.
# The first reference that resolves wins: the branch named after the version,
# then its tag, and, for the version still developed on `main` only, the
# assistant's own main branch — that version has no release references there
# until its branch is cut, so without the fallback `main` cannot assemble.
#
# The assistant's tools follow the per-package layout themselves (/etc/wazuh-indexer,
# local.env, ca/, certs/, export/), so they ship as they are built but for one edit, and
# the build checks the layout they follow rather than the text they carry: a changed
# upstream fails the build only when it brings back the shared /etc/wazuh model.

# The version developed on `main`, whose wazuh-installation-assistant release
# branch is not cut yet. Kept in lockstep with main's VERSION.json by
# tools/repository_bumper.sh (--set-as-main), like the branch resolver mapping.
ASSISTANT_MAIN_VERSION="5.1.0"

function add_wazuh_tools() {
    local version=${1}

    local archive_url="https://github.com/wazuh/wazuh-installation-assistant/archive"
    local refs=("refs/heads/${version}" "refs/tags/v${version}")
    if [[ "${version}" == "${ASSISTANT_MAIN_VERSION}" ]]; then
        refs+=("refs/heads/main")
    fi

    local src_dir
    src_dir=$(mktemp -d)

    # curl --retry only retries transient errors, so a missing reference fails
    # at once and the next one is tried.
    local ref
    for ref in "${refs[@]}"; do
        if curl -sL --connect-timeout 10 --max-time 60 --retry 3 --retry-delay 5 --fail \
            "${archive_url}/${ref}.tar.gz" -o "${src_dir}/source.tar.gz"; then
            break
        fi
        rm -f "${src_dir}/source.tar.gz"
    done
    if [ ! -f "${src_dir}/source.tar.gz" ]; then
        echo "ERROR: Could not download wazuh-installation-assistant from any of: ${refs[*]}" >&2
        exit 1
    fi
    tar -xzf "${src_dir}/source.tar.gz" -C "${src_dir}" --strip-components=1
    bash "${src_dir}/builder.sh" -c -p

    # The indexer's credential helper belongs in lib/, not tools/: it is sourced,
    # never executed, and ships non-executable.
    local lib_dir="${PATH_PRODUCT}/lib"
    mkdir -p "${lib_dir}"
    install -m 644 "${REPO_PATH}/distribution/src/lib/wazuh-indexer-credentials.sh" "${lib_dir}"/wazuh-indexer-credentials.sh

    # tools folder
    local tools_dir="${PATH_PRODUCT}/tools"
    mkdir -p "${tools_dir}"

    install -m 644 "${src_dir}/documentation-templates/wazuh/config.yml" "${tools_dir}"/config.yml
    install -m 644 "${src_dir}/wazuh-passwords-tool.sh" "${tools_dir}"/wazuh-passwords-tool.sh
    install -m 644 "${src_dir}/wazuh-certs-tool.sh" "${tools_dir}"/wazuh-certs-tool.sh

    adapt_wazuh_tool "${tools_dir}/wazuh-passwords-tool.sh"
    adapt_wazuh_tool "${tools_dir}/wazuh-certs-tool.sh"

    rm -rf "${src_dir}"
}

# Read the init system from /proc instead of ps, which is not among this package's
# dependencies, and check that the tool follows the per-package layout: it embeds no shared
# credential library and never names the shared /etc/wazuh base. The edit applies wherever the
# line is, and to none once the assistant reads /proc itself.
function adapt_wazuh_tool() {
    local tool="$1"

    sed -i 's#ps -p 1 -o comm= | grep "init"#grep "init" /proc/1/comm#' "${tool}"

    if grep -q 'wazuh-credentials.sh ------' "${tool}"; then
        echo "ERROR: ${tool} embeds the shared credential library of the /etc/wazuh model" >&2
        exit 1
    fi
    if grep -qE '/etc/wazuh([^-a-z]|$)|wazuh_base_get_dir|WAZUH_BASE_DIR' "${tool}"; then
        echo "ERROR: ${tool} still refers to the shared /etc/wazuh model" >&2
        exit 1
    fi
}

# ====
# Install plugins
# ====
function install_plugins() {
    echo "Installing OpenSearch plugins"
    local maven_repo_local="$HOME/.m2"
    for plugin in "${plugins[@]}"; do
        local plugin_from_maven="org.opensearch.plugin:${plugin}:${UPSTREAM_VERSION}.0"
        retry 3 5 mvn -Dmaven.repo.local="${maven_repo_local}" org.apache.maven.plugins:maven-dependency-plugin:2.1:get -DrepoUrl=https://repo1.maven.org/maven2 -Dartifact="${plugin_from_maven}:zip"
        OPENSEARCH_PATH_CONF=$PATH_CONF "${PATH_BIN}/opensearch-plugin" install --batch --verbose "file:${maven_repo_local}/org/opensearch/plugin/${plugin}/${UPSTREAM_VERSION}.0/${plugin}-${UPSTREAM_VERSION}.0.zip"
    done

    echo "Installing internal-built plugins"
    for plugin in "${internal_plugins[@]}"; do
        local plugin_path="${REPO_PATH}/plugins/${plugin}/build/distributions/${plugin}-${UPSTREAM_VERSION}.zip"
        OPENSEARCH_PATH_CONF=$PATH_CONF "${PATH_BIN}/opensearch-plugin" install --batch --verbose "file:${plugin_path}"
    done

    echo "Installing Wazuh plugins"
    local indexer_plugin_version="${1}.${REVISION}"
    for plugin_name in "${wazuh_plugins[@]}"; do
        # Check if the plugin is in the local maven repository. This is usually
        # case for local executions.
        local plugin_path="${maven_repo_local}/repository/org/wazuh/${plugin_name}-plugin/${indexer_plugin_version}/${plugin_name}-${indexer_plugin_version}.zip"

        # Otherwise, search for the plugins in the output folder.
        if [ -z "${plugin_from_maven_local}" ]; then
            echo "Plugin ${plugin_name} not found in local maven repository. Searching on ./${OUTPUT}/plugins"
            # Working directory at this point is: wazuh-indexer/artifacts/tmp/{rpm|deb|tar}
            plugin_path="$(pwd)/../../plugins/${plugin_name}-${indexer_plugin_version}.zip"
        fi

        OPENSEARCH_PATH_CONF=$PATH_CONF "${PATH_BIN}/opensearch-plugin" install --batch --verbose "file:${plugin_path}"
    done
}

# ====
# Install Wazuh Engine
# ====
function install_wazuh_engine() {
    echo "Installing Wazuh Engine"
    local target_dir="${1}"

    # Obtain architecture
    local engine_arch
    if [ "$ARCHITECTURE" == "x64" ]; then
        engine_arch="amd64"
    elif [ "$ARCHITECTURE" == "arm64" ]; then
        engine_arch="arm64"
    else
        echo "Error: Unsupported architecture for engine: $ARCHITECTURE"
        exit 1
    fi

    local engine_tarball
    engine_tarball=$(find "${OUTPUT}/engine" -name "wazuh-engine-*-linux-${engine_arch}.tar.gz" | head -n 1)

    if [ -z "$engine_tarball" ]; then
        echo "Error: Wazuh Engine tarball not found in ${OUTPUT}/engine for arch ${engine_arch}"
        exit 1
    fi

    mkdir -p engine_tmp
    tar -xf "$engine_tarball" -C engine_tmp

    local extracted_dir
    extracted_dir=$(find engine_tmp -maxdepth 1 -name "wazuh-engine-standalone-*" -type d | head -n 1)

    if [ ! -d "$extracted_dir" ]; then
        echo "Error: Expected directory '$extracted_dir' was not found after extraction."
        rm -rf engine_tmp
        exit 1
    fi

    # Define destination path
    local dest_path="${target_dir}/engine"
    mkdir -p "$dest_path"

    # Move content
    cp -r "$extracted_dir"/* "$dest_path"

    # Set permissions
    chmod -R 750 "$dest_path"

    # Cleanup
    rm -rf engine_tmp

    echo "Wazuh Engine installed successfully to $dest_path"
}

# ====
# Install snapshots
# ====
function install_snapshots() {
    local dest="${PATH_PLUGINS}/wazuh-indexer-content-manager/snapshots"
    # Working directory at this point is: artifacts/tmp/{rpm|deb|tar}
    local src
    src="$(pwd)/../../snapshots"
    if [ -d "${src}" ]; then
        echo "Installing snapshots to ${dest}"
        mkdir -p "${dest}"
        cp "${src}"/*.zip "${dest}/"
        # Install manifest if present (used to initialize wazuh-cti-consumers index)
        if [ -f "${src}/manifest.json" ]; then
            cp "${src}/manifest.json" "${dest}/"
            echo "Installed manifest.json"
        fi
    else
        echo "No snapshots found at ${src}, skipping"
    fi
}

# ====
# Clean
# ====
function clean() {
    echo "Cleaning temporary ${TMP_DIR} folder"
    rm -r "${OUTPUT}/tmp"
    echo "After execution, shell path is $(pwd)"
}

# ====
# Add commit to VERSION.json
# ====
function generate_installer_version_file() {
    local dir
    dir="${1}"
    jq \
      --arg commit "${INDEXER_HASH}-${PLUGINS_HASH}-${REPORTING_HASH}-${SECURITY_HASH}-${NOTIFICATIONS_HASH}-${ALERTING_HASH}-${SECURITY_PLUGIN_HASH}" \
      '. + {"commit": $commit}' \
      "${REPO_PATH}"/VERSION.json > "${dir}"/VERSION.json
}

# ====
# Tar assemble
# ====
function assemble_tar() {
    cd "${TMP_DIR}"

    # Extract
    echo "Extract ${ARTIFACT_BUILD_NAME} archive"
    tar -zvxf "${ARTIFACT_BUILD_NAME}"
    local decompressed_tar_dir
    decompressed_tar_dir=$(ls -d wazuh-indexer-*/)

    generate_installer_version_file "${decompressed_tar_dir}"

    PATH_PRODUCT="${decompressed_tar_dir}"
    PATH_CONF="${decompressed_tar_dir}/config"
    PATH_BIN="${decompressed_tar_dir}/bin"
    PATH_PLUGINS="${decompressed_tar_dir}/plugins"

    # Install plugins
    install_plugins "${PRODUCT_VERSION}"
    install_snapshots

    # Install Wazuh Engine
    install_wazuh_engine "${decompressed_tar_dir}"

    # Swap configuration files
    add_configuration_files
    remove_unneeded_files
    add_wazuh_tools "${PRODUCT_VERSION}"

    # Pack
    archive_name="wazuh-indexer-${PRODUCT_VERSION}"
    tar -czvf "${archive_name}-${SUFFIX}.${EXT}" "${archive_name}"
    cd ../../..
    cp "${TMP_DIR}/${archive_name}-${SUFFIX}.${EXT}" "${OUTPUT}/dist/$ARTIFACT_PACKAGE_NAME"

    clean
}

# ====
# RPM assemble
# ====
function assemble_rpm() {
    # Validate the changelog, as rpmbuild does not fail on an unordered one
    bash build-scripts/check_rpm_changelog.sh "distribution/packages/src/rpm/wazuh-indexer.rpm.spec"

    # Copy spec
    cp "distribution/packages/src/rpm/wazuh-indexer.rpm.spec" "${TMP_DIR}"

    cd "${TMP_DIR}"
    local src_path="./usr/share/wazuh-indexer"
    PATH_PRODUCT="${src_path}"
    PATH_CONF="./etc/wazuh-indexer"
    PATH_BIN="${src_path}/bin"
    PATH_PLUGINS="${src_path}/plugins"

    # Extract min-package. Creates usr/, etc/ and var/ in the current directory
    echo "Extract ${ARTIFACT_BUILD_NAME} archive"
    rpm2cpio "${ARTIFACT_BUILD_NAME}" | cpio -imdv

    generate_installer_version_file "${src_path}"

    # Install plugins
    install_plugins "${PRODUCT_VERSION}"
    install_snapshots

    # Install Wazuh Engine
    install_wazuh_engine "${src_path}"

    # Swap configuration files
    add_configuration_files
    remove_unneeded_files
    add_wazuh_tools "${PRODUCT_VERSION}"

    # Generate final package
    local topdir
    local spec_file="wazuh-indexer.rpm.spec"
    topdir=$(pwd)
    rpmbuild --bb \
        --define "_topdir ${topdir}" \
        --define "_version ${PRODUCT_VERSION}" \
        --define "_architecture ${SUFFIX}" \
        --define "_release ${REVISION}" \
        ${spec_file}

    # Move to the root folder, copy the package and clean.
    cd ../../..
    package_name="wazuh-indexer-${PRODUCT_VERSION}-${REVISION}.${SUFFIX}.${EXT}"
    cp "${TMP_DIR}/RPMS/${SUFFIX}/${package_name}" "${OUTPUT}/dist/$ARTIFACT_PACKAGE_NAME"

    clean
}

# ====
# DEB assemble
# ====
function assemble_deb() {
    # Copy spec
    cp "distribution/packages/src/deb/Makefile" "${TMP_DIR}"
    cp "distribution/packages/src/deb/debmake_install.sh" "${TMP_DIR}"
    cp -r "distribution/packages/src/deb/debian" "${TMP_DIR}"
    chmod a+x "${TMP_DIR}/debmake_install.sh"

    cd "${TMP_DIR}"
    local src_path="./usr/share/wazuh-indexer"
    PATH_PRODUCT="${src_path}"
    PATH_CONF="./etc/wazuh-indexer"
    PATH_BIN="${src_path}/bin"
    PATH_PLUGINS="${src_path}/plugins"

    # Extract min-package. Creates usr/, etc/ and var/ in the current directory
    echo "Extract ${ARTIFACT_BUILD_NAME} archive"
    ar xf "${ARTIFACT_BUILD_NAME}" data.tar.gz
    tar zvxf data.tar.gz

    generate_installer_version_file "${src_path}"

    # Install plugins
    install_plugins "${PRODUCT_VERSION}"
    install_snapshots

    # Install Wazuh Engine
    install_wazuh_engine "${src_path}"

    # Swap configuration files
    add_configuration_files
    remove_unneeded_files
    add_wazuh_tools "${PRODUCT_VERSION}"

    # Configure debmake to only generate binaries
    echo 'DEBUILD_DPKG_BUILDPACKAGE_OPTS="-us -uc -ui -b"' >~/.devscripts
    # Configure debuild to skip lintian
    echo 'DEBUILD_LINTIAN_OPTS="--no-lintian"' >>~/.devscripts

    # Generate final package
    debmake \
        --fullname "Wazuh Team" \
        --email "hello@wazuh.com" \
        --invoke debuild \
        --package wazuh-indexer \
        --native \
        --revision "${REVISION}" \
        --upstreamversion "${PRODUCT_VERSION}-${REVISION}"

    # Move to the root folder, copy the package and clean.
    cd ../../..
    package_name="wazuh-indexer_${PRODUCT_VERSION}-${REVISION}_${SUFFIX}.${EXT}"
    # debmake creates the package one level above
    cp "${TMP_DIR}/../${package_name}" "${OUTPUT}/dist/$ARTIFACT_PACKAGE_NAME"

    clean
}

# ====
# Main function
# ====
function main() {
    parse_args "${@}"

    echo "Assembling wazuh-indexer for $PLATFORM-$DISTRIBUTION-$ARCHITECTURE"

    REPO_PATH="$(pwd)"

    UPSTREAM_VERSION=$(bash build-scripts/opensearch_version.sh)
    PRODUCT_VERSION=$(bash build-scripts/product_version.sh)
    ### Get the commit hash ID
    INDEXER_HASH=$(git rev-parse --short HEAD)
    ARTIFACT_BUILD_NAME=$(ls "${OUTPUT}/dist/" | grep "wazuh-indexer-min.*$SUFFIX.*\.$EXT")
    ARTIFACT_PACKAGE_NAME=${ARTIFACT_BUILD_NAME/-min/}

    # Create temporal directory and copy the min package there for extraction
    TMP_DIR="${OUTPUT}/tmp/${TARGET}"
    mkdir -p "$TMP_DIR"
    cp "${OUTPUT}/dist/$ARTIFACT_BUILD_NAME" "${TMP_DIR}"

    case $PACKAGE in
    tar)
        assemble_tar
        ;;
    rpm)
        assemble_rpm
        ;;
    deb)
        assemble_deb
        ;;
    esac

    # Create checksum
    sha512sum "${OUTPUT}/dist/$ARTIFACT_PACKAGE_NAME" >"${OUTPUT}/dist/$ARTIFACT_PACKAGE_NAME".sha512
}

main "${@}"
