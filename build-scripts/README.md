# Wazuh Indexer packages generation guide

This guide includes instructions to generate distribution packages locally using Docker.

Wazuh Indexer supports any of these combinations:

- distributions: `['tar', 'deb', 'rpm']`
- architectures: `['x64', 'arm64']`

Windows is currently not supported.

The process to build packages requires Docker and Docker Compose.

- [Install Docker](https://docs.docker.com/engine/install/)
- [Install Docker Compose](https://docs.docker.com/compose/install/linux/)

Before you get started, make sure to clean your environment by running `./gradlew clean`.

## Pre-requisites

1. Install [Docker](https://docs.docker.com/engine/install/) as per its instructions.

2. Your workstation must meet the minimum hardware requirements:

   - 8 GB of RAM (minimum)
   - 4 cores

   The more resources the better ☺

3. Clone the [wazuh-indexer](https://github.com/wazuh/wazuh-indexer).

4. **A `wazuh-engine` tarball is required** to build the Wazuh Indexer package. Follow the [Engine build instructions](https://github.com/wazuh/wazuh/blob/main/src/engine/standalone/README.md) in the `wazuh/wazuh` repository to produce it. The resulting `.tar.gz` is passed to `builder.sh` via the `-e` flag.

## Building wazuh-indexer packages

The `builder` image automates the build and assemble process for the Wazuh Indexer and its plugins, making it easy to create packages on any system.

Use the script under `wazuh-indexer/build-scripts/builder/builder.sh` to build a package.

```bash
./builder.sh -h
Usage: ./builder.sh [args]

Arguments:
-p INDEXER_PLUGINS_BRANCH       [Optional] wazuh-indexer-plugins repo branch, default is 'main'.
-r INDEXER_REPORTING_BRANCH     [Optional] wazuh-indexer-reporting repo branch, default is 'main'.
-s SECURITY_ANALYTICS_BRANCH    [Optional] wazuh-indexer-security-analytics repo branch, default is 'main'.
-n INDEXER_NOTIFICATIONS_BRANCH [Optional] wazuh-indexer-notifications repo branch, default is 'main'.
-t INDEXER_ALERTING_BRANCH      [Optional] wazuh-indexer-alerting repo branch, default is 'main'.
-c COMMON_UTILS_BRANCH          [Optional] wazuh-indexer-common-utils repo branch, default is 'main'.
-u SECURITY_BRANCH              [Optional] wazuh-indexer-security repo branch, default is 'main'.
-e ENGINE_TARBALL               [Required for all and package] Path to wazuh-engine tarball (.tar.gz) on the host.
-R REVISION     [Optional] Package revision, default is '0'.
-S STAGE        [Optional] Staging build, default is 'false'.
-d DISTRIBUTION [Optional] Distribution, default is 'rpm'.
-a ARCHITECTURE [Optional] Architecture, default is 'x64'.
-b BUILD_PHASE  [Optional] Stage to run: all, build or package, default is 'all'.
-i BUILDER_IMAGE [Optional] Builder image to pull instead of building it, e.g. quay.io/wazuh/wazuh-indexer-builder:<tag>. If it cannot be pulled, the image is built locally.
-D      Destroy the docker environment
-h      Print help
```

The example below it will generate a wazuh-indexer package for Debian based systems, for the x64 architecture, using 1 as revision number and using the production naming convention.

```bash
# Within wazuh-indexer/build-scripts/builder
bash builder.sh -d deb -a x64 -R 1 -S true -e ./wazuh-engine-5.0.0-linux-amd64.tar.gz
```

The resulting package will be stored at `wazuh-indexer/artifacts/dist`.

### Using the published builder image

By default `builder.sh` builds the builder image from `builder/Dockerfile` on every run. The CI workflows instead pull a published image, which saves that build (about 35 s on x64 and several minutes on arm64). The image is tagged with a hash of `builder/Dockerfile` and `builder/entrypoint.sh`, so a new image is published only when one of them changes. To get the tag of your checkout and use the image:

```bash
bash build-scripts/ci/builder_image_tag.sh
# Within wazuh-indexer/build-scripts/builder
bash builder.sh -i quay.io/wazuh/wazuh-indexer-builder:<tag> -d deb -a x64 -e ./wazuh-engine-5.0.0-linux-amd64.tar.gz
```

The `BUILDER_IMAGE` environment variable does the same when `-i` is not given. If the tag does not exist in the registry, because you changed one of those files, the build falls back to building the image locally.

To rebuild a published tag, for example to pick up apt updates, run the `5_builderpackage_builder_image.yml` workflow by hand with `force`. How CI selects the image, the force procedure and the tag retention are in [REFERENCE.md](./REFERENCE.md#builder-image).

### Running the build stages separately

By default the builder runs end to end (`-b all`). The process has two stages that can also run on their own, which is how the package workflow runs them, so that the compilation does not wait for the engine:

- **`build`**: clones the plugin repositories, builds the plugins (common-utils first) and the OpenSearch core. It does not need the engine, so `-e` is not required.
- **`package`**: sets up the engine, downloads the CTI snapshots, names the package and assembles it. It does not clone or compile anything: it uses what the `build` stage left in the workspace (the stage contract, see [REFERENCE.md](./REFERENCE.md#builder-stages)).

```bash
# Within wazuh-indexer/build-scripts/builder
bash builder.sh -b build -d deb -a x64 -R 1
bash builder.sh -b package -d deb -a x64 -R 1 -S true -e ./wazuh-engine-5.0.0-linux-amd64.tar.gz
```

- Both stages must get the same `-d`, `-a` and `-R`. `-S` is only used by `package`.
- The plugin branches (`-p`, `-r`, `-s`, `-n`, `-t`, `-c`, `-u`) are only used by `build`.
- The `package` stage checks that the stage contract is complete and fails listing what is missing. It also fails if the checked-out wazuh-indexer commit differs from the one the `build` stage recorded.
- `build` cleans `artifacts/dist`, `artifacts/tmp`, `artifacts/core` and the Gradle distribution outputs before compiling. `package` cleans `artifacts/dist` and `artifacts/tmp`.
- The stage can also be set with the `BUILD_PHASE` environment variable when `-b` is not given.
- The engine tarball must keep its name, `wazuh-engine-<version>-linux-<amd64|arm64>.tar.gz`: the assembly looks it up by that pattern.

> The `STAGE` option defines the naming of the package. When set to `false`, the package will be unequivocally named with the commits' SHA of the `wazuh-indexer`, `wazuh-indexer-plugins`, `wazuh-indexer-reporting`, `wazuh-indexer-security-analytics`, `wazuh-indexer-notifications`, `wazuh-indexer-alerting` and `wazuh-indexer-security` repositories, in that order. For example: `wazuh-indexer_<version>-<revision>_x86_64_aff30960363-846f143-494d125-9c0c1fe.rpm`.

## Building wazuh-indexer Docker images

The [docker](./docker) folder contains the code to build Docker images. Below there is an example of the command needed to build the image. Set the build arguments and the image tag accordingly.

The Docker image is built from a wazuh-indexer tarball (tar.gz), which must be placed in `wazuh-indexer/build-scripts/docker` and named following the convention `wazuh-indexer-<arch>.tar.gz`, where `<arch>` matches Docker's architecture naming (`amd64` or `arm64`).

```bash
# Copy and rename the tarball to the expected name (from wazuh-indexer/build-scripts/docker)
cp wazuh-indexer_<version>-<revision>_linux-x64.tar.gz wazuh-indexer-amd64.tar.gz

# Build the image
docker build --build-arg="VERSION=<version>" --tag=wazuh-indexer:<version>-<revision> --progress=plain --no-cache .
```

Then, start a container with:

```bash
docker run -p 9200:9200 -it --rm wazuh-indexer:<version>-<revision>
```

The `build-and-push-docker-image.sh` script automates the process to build and push Wazuh Indexer Docker images to our repository in quay.io. The script takes several parameters. Use the `-h` option to display them.

To push images, credentials must be set at environment level:

- QUAY_USERNAME
- QUAY_TOKEN

```bash
Usage: build-scripts/build-and-push-docker-image.sh [args]

Arguments:
-a ARCHITECTURE [Optional] Target architecture (amd64 or arm64), default is host arch.
-r REVISION     [Optional] Revision qualifier, default is 0.
-h help
```

The script will stop if the credentials are not set, or if the expected tarball is not found.

This script is used in the `5_builderpackage_docker.yml` **GitHub Workflow**, which is used to automate the process even more. When possible, **prefer this method**.

**Note**: all the scripts under the `ci` folder are used in the GitHub workflows and are not intended to be used manually..
