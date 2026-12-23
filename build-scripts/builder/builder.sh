#!/bin/bash

# Start container with required tools to build packages
# Requires Docker
# Script usage: bash ./builder.sh

set -e

# ====
# Checks that the script is run from the intended location
# ====
function check_project_root_folder() {
    current=$(basename "$(pwd)")

    if [[ "$1" != "./builder.sh" && "$1" != "builder.sh" ]]; then
        echo "Run the script from its location"
        usage
        exit 1
    fi
    # Change working directory to the root of the repository
    cd ../..
}

# ====
# Parse arguments
# ====
function parse_args() {

    while getopts ":p:r:s:n:t:c:u:R:S:d:a:e:b:i:Dh" arg; do
        case $arg in
        h)
            usage
            exit 1
            ;;
        p)
            INDEXER_PLUGINS_BRANCH=$OPTARG
            ;;
        r)
            INDEXER_REPORTING_BRANCH=$OPTARG
            ;;
        s)
            SECURITY_ANALYTICS_BRANCH=$OPTARG
            ;;
        n)
            NOTIFICATIONS_BRANCH=$OPTARG
            ;;
        t)
            ALERTING_BRANCH=$OPTARG
            ;;
        c)
            COMMON_UTILS_BRANCH=$OPTARG
            ;;
        u)
            SECURITY_BRANCH=$OPTARG
            ;;
        e)
            ENGINE_TARBALL=$OPTARG
            ;;
        b)
            BUILD_PHASE=$OPTARG
            ;;
        i)
            BUILDER_IMAGE=$OPTARG
            ;;
        R)
            REVISION=$OPTARG
            ;;
        S)
            IS_STAGE=$OPTARG
            ;;
        d)
            DISTRIBUTION=$OPTARG
            ;;
        a)
            ARCHITECTURE=$OPTARG
            ;;
        D)
            DESTROY=true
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

    ## Set defaults:
    [ -z "$INDEXER_PLUGINS_BRANCH" ] && INDEXER_PLUGINS_BRANCH="main"
    [ -z "$INDEXER_REPORTING_BRANCH" ] && INDEXER_REPORTING_BRANCH="main"
    [ -z "$SECURITY_ANALYTICS_BRANCH" ] && SECURITY_ANALYTICS_BRANCH="main"
    [ -z "$NOTIFICATIONS_BRANCH" ] && NOTIFICATIONS_BRANCH="main"
    [ -z "$ALERTING_BRANCH" ] && ALERTING_BRANCH="main"
    [ -z "$COMMON_UTILS_BRANCH" ] && COMMON_UTILS_BRANCH="main"
    [ -z "$SECURITY_BRANCH" ] && SECURITY_BRANCH="main"
    [ -z "$REVISION" ] && REVISION="0"
    [ -z "$IS_STAGE" ] && IS_STAGE="false"
    [ -z "$DISTRIBUTION" ] && DISTRIBUTION="rpm"
    [ -z "$ARCHITECTURE" ] && ARCHITECTURE="x64"
    [ -z "$DESTROY" ] && DESTROY=false
    # An exported BUILD_PHASE is honoured when -b is not given.
    [ -z "$BUILD_PHASE" ] && BUILD_PHASE="all"

    case "$BUILD_PHASE" in
    all | build | package) ;;
    *)
        echo "Error: invalid build phase '${BUILD_PHASE}', expected all, build or package."
        usage
        exit 1
        ;;
    esac
}

# ====
# Displays usage
# ====
function usage() {
    echo "Usage: $0 [args]"
    echo ""
    echo "Arguments:"
    echo -e "-p INDEXER_PLUGINS_BRANCH\t[Optional] wazuh-indexer-plugins repo branch, default is 'main'."
    echo -e "-r INDEXER_REPORTING_BRANCH\t[Optional] wazuh-indexer-reporting repo branch, default is 'main'."
    echo -e "-s SECURITY_ANALYTICS_BRANCH\t[Optional] wazuh-indexer-security-analytics repo branch, default is 'main'."
    echo -e "-n NOTIFICATIONS_BRANCH\t\t[Optional] wazuh-indexer-notifications repo branch, default is 'main'."
    echo -e "-t ALERTING_BRANCH\t\t[Optional] wazuh-indexer-alerting repo branch, default is 'main'."
    echo -e "-c COMMON_UTILS_BRANCH\t\t[Optional] wazuh-indexer-common-utils repo branch, default is 'main'."
    echo -e "-u SECURITY_BRANCH\t\t[Optional] wazuh-indexer-security repo branch, default is 'main'."
    echo -e "-e ENGINE_TARBALL\t\t[Required for all and package] Path to wazuh-engine tarball (.tar.gz) on the host."
    echo -e "-R REVISION\t[Optional] Package revision, default is '0'."
    echo -e "-S STAGE\t[Optional] Staging build, default is 'false'."
    echo -e "-d DISTRIBUTION\t[Optional] Distribution, default is 'rpm'."
    echo -e "-a ARCHITECTURE\t[Optional] Architecture, default is 'x64'."
    echo -e "-b BUILD_PHASE\t[Optional] Stage to run: all, build or package, default is 'all'."
    echo -e "-i BUILDER_IMAGE\t[Optional] Builder image to pull instead of building it, e.g. quay.io/wazuh/wazuh-indexer-builder:<tag>. If it cannot be pulled, the image is built locally."
    echo -e "-D\tDestroy the docker environment"
    echo -e "-h\tPrint help"
}

# ====
# Main function
# ====
function main() {
    check_project_root_folder $0
    compose_file="build-scripts/${current}/compose.yml"
    # Prefer the Docker Compose v2 plugin; fall back to standalone docker-compose
    # (v1) when the plugin isn't installed (e.g. runners without it).
    if docker compose version >/dev/null 2>&1; then
        compose_cmd="docker compose -f $compose_file"
    elif command -v docker-compose >/dev/null 2>&1; then
        compose_cmd="docker-compose -f $compose_file"
    else
        echo "Error: neither 'docker compose' nor 'docker-compose' is available." >&2
        exit 1
    fi
    REPO_PATH=$(pwd)
    VERSION="$(bash ${REPO_PATH}/build-scripts/product_version.sh)"

    parse_args "${@}"

    export REPO_PATH
    export VERSION
    export INDEXER_PLUGINS_BRANCH
    export INDEXER_REPORTING_BRANCH
    export SECURITY_ANALYTICS_BRANCH
    export NOTIFICATIONS_BRANCH
    export ALERTING_BRANCH
    export COMMON_UTILS_BRANCH
    export SECURITY_BRANCH
    export ENGINE_TARBALL
    export REVISION
    export IS_STAGE
    export DISTRIBUTION
    export ARCHITECTURE
    export BUILD_PHASE
    export BUILDER_IMAGE

    if [[ "$DESTROY" == true || "$DESTROY" == "1" ]]; then
        $compose_cmd down -v
        exit 0
    fi

    if [ "$BUILD_PHASE" != "build" ] && [ -z "$ENGINE_TARBALL" ]; then
        echo "Error: -e ENGINE_TARBALL is required for the '${BUILD_PHASE}' phase."
        usage
        exit 1
    fi

    # Use a published builder image when one is given; otherwise, or if it cannot be
    # pulled, build it from the Dockerfile.
    build_flag="--build"
    if [ -n "$BUILDER_IMAGE" ]; then
        if docker pull "$BUILDER_IMAGE"; then
            build_flag="--no-build"
        else
            echo "Warning: could not pull ${BUILDER_IMAGE}, building the builder image locally." >&2
            BUILDER_IMAGE=""
            export BUILDER_IMAGE
        fi
    fi

    # Fail the job if the builder container exits non-zero.
    $compose_cmd up $build_flag --abort-on-container-exit --exit-code-from wazuh-indexer-builder
    #$compose_cmd down -v
}

main "$@"
