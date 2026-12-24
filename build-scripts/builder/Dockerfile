# Use the Ubuntu jammy image from AWS ECR Public (no pull-rate limits on CodeBuild).
# Pinned by digest (multi-arch index): bump it deliberately, never by tag.
FROM public.ecr.aws/ubuntu/ubuntu:jammy@sha256:6b9a65177e10e66138afa53e4d7d6d501e294980ef532adc55af51eaf459e398

USER root

# Set environment variables for non-interactive installation
ENV DEBIAN_FRONTEND=noninteractive

# Update the package list and install necessary tools
RUN apt-get update && \
    apt-get install -y curl gnupg lsb-release && \
    curl -fsSL https://www.aptly.info/pubkey.txt | gpg --dearmor -o /usr/share/keyrings/aptly.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/aptly.gpg] http://repo.aptly.info/ squeeze main" | tee /etc/apt/sources.list.d/aptly.list && \
    apt-get update -y && \
    apt-get install -y --no-install-recommends \
    wget \
    unzip \
    git \
    build-essential \
    debmake \
    debhelper-compat \
    libxext6 \
    libx11-6 \
    libxi6 \
    libxtst6 \
    libxrender1 \
    aptly \
    cpio \
    rpm \
    rpm2cpio \
    maven \
    jq \
    python3 \
    python3-debian \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Architecture-aware JDK 25 from Adoptium/Temurin, which ships both x64 and
# aarch64 Linux builds (the OpenJDK RI is x64-only). The release and the SHA-256
# of each tarball are pinned: to update the JDK, change the three ARGs below.
# TARGETARCH from Buildx, else the host arch. --strip-components keeps JAVA_HOME
# stable at /opt/jdk-25.
ARG TARGETARCH
ARG JDK_RELEASE=25.0.5.1+2
ARG JDK_SHA256_X64=760f91b22c3efc9bd1b64ff950598231be82928cc807e30691a0e7a2995a62c0
ARG JDK_SHA256_AARCH64=c37879e0d08eeb1baa69fcbb7758cd455b7b1c0ceab1e2a136ccb1713c530984
RUN set -eux; \
    arch="${TARGETARCH:-$(dpkg --print-architecture)}"; \
    case "$arch" in \
      amd64) jdk_arch="x64"; jdk_sha256="${JDK_SHA256_X64}" ;; \
      arm64) jdk_arch="aarch64"; jdk_sha256="${JDK_SHA256_AARCH64}" ;; \
      *) echo "Unsupported architecture: $arch" >&2; exit 1 ;; \
    esac; \
    jdk_file="OpenJDK25U-jdk_${jdk_arch}_linux_hotspot_$(echo "${JDK_RELEASE}" | tr '+' '_').tar.gz"; \
    wget -O "/tmp/${jdk_file}" \
      "https://github.com/adoptium/temurin25-binaries/releases/download/jdk-${JDK_RELEASE%+*}%2B${JDK_RELEASE#*+}/${jdk_file}"; \
    echo "${jdk_sha256}  /tmp/${jdk_file}" | sha256sum -c -; \
    mkdir -p /opt/jdk-25; \
    tar xzf "/tmp/${jdk_file}" -C /opt/jdk-25 --strip-components=1; \
    rm -f "/tmp/${jdk_file}"

# Set JAVA_HOME environment variable
ENV JAVA_HOME=/opt/jdk-25
ENV PATH=$JAVA_HOME/bin:$PATH
ENV GRADLE_OPTS="-Xmx2048m -XX:ReservedCodeCacheSize=440m -Dmaven.repo.local=/var/m2"
ENV GRADLE_USER_HOME=/var/gradle

# Clean up APT when done
RUN apt-get clean && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Create a non-root user
RUN addgroup --gid 1000 wazuh-indexer && \
    adduser --ingroup wazuh-indexer --uid 1000 wazuh-indexer

# Gradle/Maven caches outside the bind-mounted workspace, owned by UID 1000.
RUN mkdir -p /var/gradle /var/m2 && \
    chown wazuh-indexer:wazuh-indexer /var/gradle /var/m2

# Create repositories path
RUN mkdir -p /repositories/wazuh-indexer-plugins && \
    mkdir -p /repositories/wazuh-indexer-reporting && \
    mkdir -p /repositories/wazuh-indexer-security-analytics && \
    mkdir -p /repositories/wazuh-indexer-common-utils && \
    mkdir -p /repositories/wazuh-indexer-notifications && \
    mkdir -p /repositories/wazuh-indexer-alerting && \
    mkdir -p /repositories/wazuh-indexer-security && \
    chown wazuh-indexer:wazuh-indexer /repositories/wazuh-indexer-plugins && \
    chown wazuh-indexer:wazuh-indexer /repositories/wazuh-indexer-reporting && \
    chown wazuh-indexer:wazuh-indexer /repositories/wazuh-indexer-security-analytics && \
    chown wazuh-indexer:wazuh-indexer /repositories/wazuh-indexer-common-utils && \
    chown wazuh-indexer:wazuh-indexer /repositories/wazuh-indexer-notifications && \
    chown wazuh-indexer:wazuh-indexer /repositories/wazuh-indexer-alerting && \
    chown wazuh-indexer:wazuh-indexer /repositories/wazuh-indexer-security

RUN git config --system --add safe.directory '*'

# Copy your build scripts into the container as root
COPY build-scripts/builder/entrypoint.sh /

# Change file permissions as root
RUN chmod +x /entrypoint.sh

# Switch to non-root user
USER wazuh-indexer

# Set the working directory
WORKDIR /home/wazuh-indexer

# Entry point to the build script
ENTRYPOINT ["/entrypoint.sh"]
