#!/bin/bash
# docker-entrypoint.sh
# Configures the UniFi Network Application for an external MongoDB
# instance and starts the application in the foreground as root.
set -e

SYSTEM_PROPS="${UNIFI_DATA_DIR}/system.properties"

# ── Configure external MongoDB ────────────────────────────────
echo "==> Configuring MongoDB connection (${MONGO_HOST}:${MONGO_PORT})"
mkdir -p "${UNIFI_DATA_DIR}"

# Build a MongoDB URI
if [ -n "${MONGO_USER}" ] && [ -n "${MONGO_PASS}" ]; then
    MONGO_URI="mongodb://${MONGO_USER}:${MONGO_PASS}@${MONGO_HOST}:${MONGO_PORT}/${MONGO_DBNAME}"
else
    MONGO_URI="mongodb://${MONGO_HOST}:${MONGO_PORT}/${MONGO_DBNAME}"
fi

# Write / update system.properties
if [ ! -f "${SYSTEM_PROPS}" ]; then
    touch "${SYSTEM_PROPS}"
fi

set_property() {
    local key="$1"
    local value="$2"
    # Escape characters that are special to sed when used with the '|' delimiter
    local escaped_value
    escaped_value=$(printf '%s' "${value}" | sed 's/[\\|&]/\\&/g')
    if grep -q "^${key}=" "${SYSTEM_PROPS}" 2>/dev/null; then
        sed -i "s|^${key}=.*|${key}=${escaped_value}|" "${SYSTEM_PROPS}"
    else
        printf '%s=%s\n' "${key}" "${value}" >> "${SYSTEM_PROPS}"
    fi
}

set_property "db.mongo.local"  "false"
set_property "db.mongo.uri"    "${MONGO_URI}"
set_property "unifi.db.name"   "${MONGO_DBNAME}"

echo "==> system.properties written to ${SYSTEM_PROPS}"

# ── Start UniFi Network Application ──────────────────────────
echo "==> Starting UniFi Network Application (JVM max heap: ${JVM_MAX_HEAP_SIZE}m)"
exec java \
    -Dunifi.datadir="${UNIFI_DATA_DIR}" \
    -Dunifi.logdir="${UNIFI_LOG_DIR}" \
    -Dunifi.rundir="${UNIFI_RUN_DIR}" \
    -Djava.awt.headless=true \
    -Dfile.encoding=UTF-8 \
    -XX:+UseParallelGC \
    -Xms64m \
    -Xmx"${JVM_MAX_HEAP_SIZE}m" \
    -jar /usr/lib/unifi/lib/ace.jar start
