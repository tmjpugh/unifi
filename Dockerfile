# ============================================================
# UniFi Network Application – Docker Image
# Runs as root
# Base: Ubuntu 22.04 LTS (Jammy)
# ============================================================
FROM ubuntu:22.04

LABEL maintainer="tmjpugh"
LABEL description="UniFi Network Application"
LABEL org.opencontainers.image.source="https://github.com/tmjpugh/unifi"

# ── Environment ──────────────────────────────────────────────
ENV DEBIAN_FRONTEND=noninteractive
ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ENV UNIFI_DATA_DIR=/usr/lib/unifi/data
ENV UNIFI_LOG_DIR=/usr/lib/unifi/logs
ENV UNIFI_RUN_DIR=/usr/lib/unifi/run

# MongoDB connection (override via docker-compose or -e flags)
ENV MONGO_HOST=mongo
ENV MONGO_PORT=27017
ENV MONGO_DBNAME=unifi
ENV MONGO_USER=""
ENV MONGO_PASS=""

# JVM heap (MB); increase for large deployments
ENV JVM_MAX_HEAP_SIZE=1024

# ── System dependencies ───────────────────────────────────────
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        curl \
        gnupg \
        ca-certificates \
        openjdk-17-jre-headless \
        jsvc \
        libcap2 \
        binutils \
        equivs \
    && rm -rf /var/lib/apt/lists/*

# ── Dummy MongoDB packages ────────────────────────────────────
# The UniFi apt package has hard dependencies on mongodb-org-server and
# related packages. We satisfy those dependencies with dummy packages so
# that NO local MongoDB server is installed — the application connects to
# the external MongoDB container defined via environment variables.
RUN for pkg in \
        mongodb-org \
        mongodb-org-server \
        mongodb-org-mongos \
        mongodb-org-database \
        mongodb-org-tools \
        mongodb-org-database-tools-extra \
        mongodb-org-shell; \
    do \
        printf 'Section: misc\nPriority: optional\nStandards-Version: 3.9.2\nPackage: %s\nVersion: 999\nArchitecture: all\nDescription: Dummy – external MongoDB container used instead\n' \
            "${pkg}" > /tmp/${pkg}.ctl; \
        cd /tmp && equivs-build /tmp/${pkg}.ctl; \
    done && \
    dpkg -i /tmp/mongodb-org_999_all.deb \
            /tmp/mongodb-org-server_999_all.deb \
            /tmp/mongodb-org-mongos_999_all.deb \
            /tmp/mongodb-org-database_999_all.deb \
            /tmp/mongodb-org-tools_999_all.deb \
            /tmp/mongodb-org-database-tools-extra_999_all.deb \
            /tmp/mongodb-org-shell_999_all.deb && \
    apt-get purge -y --autoremove equivs && \
    rm -rf /var/lib/apt/lists/* /tmp/mongodb-*

# ── UniFi Network Application ─────────────────────────────────
# Add the official Ubiquiti apt repository and install UniFi
RUN curl -fsSL https://dl.ui.com/unifi/unifi-repo.gpg \
        -o /usr/share/keyrings/unifi-repo.gpg && \
    echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/unifi-repo.gpg ] \
https://www.ui.com/downloads/unifi/debian stable ubiquiti" \
        > /etc/apt/sources.list.d/unifi.list && \
    apt-get update && \
    apt-get install -y --no-install-recommends unifi && \
    rm -rf /var/lib/apt/lists/*

# ── Runtime directories ───────────────────────────────────────
RUN mkdir -p "${UNIFI_DATA_DIR}" "${UNIFI_LOG_DIR}" "${UNIFI_RUN_DIR}"

# ── Entrypoint ────────────────────────────────────────────────
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

# ── Ports ─────────────────────────────────────────────────────
# 8443  – HTTPS web UI / controller API
# 8080  – Device inform (HTTP)
# 8880  – HTTP portal redirect
# 8843  – HTTPS portal redirect
# 3478  – STUN (UDP)
# 10001 – AP discovery (UDP)
# 6789  – Mobile throughput test
EXPOSE 8443/tcp 8080/tcp 8880/tcp 8843/tcp 3478/udp 10001/udp 6789/tcp

# ── Volumes ───────────────────────────────────────────────────
VOLUME ["/usr/lib/unifi/data", "/usr/lib/unifi/logs"]

ENTRYPOINT ["docker-entrypoint.sh"]
