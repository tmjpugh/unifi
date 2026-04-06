# UniFi Network Application – Docker

A self-hosted Docker setup for the [Ubiquiti UniFi Network Application](https://ui.com/download/releases/network-server), running as **root** inside the container with an external MongoDB backend managed by Docker Compose.

---

## Table of Contents

- [Overview](#overview)
- [Repository Structure](#repository-structure)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Building the Image](#building-the-image)
- [Running with Docker Compose](#running-with-docker-compose)
- [Ports Reference](#ports-reference)
- [Volumes Reference](#volumes-reference)
- [Environment Variables](#environment-variables)
- [First-Time Setup (Web UI)](#first-time-setup-web-ui)
- [Updating UniFi](#updating-unifi)
- [Troubleshooting](#troubleshooting)
- [Security Considerations](#security-considerations)
- [License](#license)

---

## Overview

| Component | Version / Image |
|-----------|----------------|
| Base OS   | Ubuntu 22.04 LTS |
| Java      | OpenJDK 17 JRE |
| UniFi     | Latest stable via Ubiquiti apt repo |
| MongoDB   | `mongo:7.0` (official image) |

The container is intentionally run as **root** so that UniFi can bind to privileged ports and manage its own data directories without additional capability grants.

> **MongoDB separation:** The UniFi apt package normally depends on `mongodb-org-server` and related packages. The Dockerfile uses `equivs` to create lightweight dummy packages that satisfy those apt dependencies without installing a local MongoDB server. All database operations go to the external MongoDB container in the Compose stack.

---

## Repository Structure

```
.
├── .env.example             # Template for credentials – copy to .env before first run
├── .gitignore               # Excludes .env from version control
├── Dockerfile               # UniFi Network Application image
├── docker-compose.yml       # Orchestrates UniFi + MongoDB
├── docker-entrypoint.sh     # Startup script (configures MongoDB, launches UniFi)
└── README.md                # This file
```

---

## Prerequisites

- [Docker Engine](https://docs.docker.com/engine/install/) 24.0 or later
- [Docker Compose](https://docs.docker.com/compose/install/) v2.20 or later (plugin or standalone)
- Ports `8443`, `8080`, `8880`, `8843`, `3478/udp`, `10001/udp`, `6789` available on the host

Verify your versions:

```bash
docker --version
docker compose version
```

---

## Quick Start

```bash
git clone https://github.com/tmjpugh/unifi.git
cd unifi

# 1. Create your local environment file and set strong credentials
cp .env.example .env
#    Edit .env: change MONGO_ROOT_PASS (and optionally other values)

# 2. Build and start the stack
docker compose up -d
```

Then open the web UI at **https://\<host-ip\>:8443** and complete the setup wizard.

> **Note:** The first build can take several minutes while the UniFi package is downloaded.

---

## Building the Image

Build the image manually (useful for testing customisations):

```bash
docker build -t unifi-network-app:latest .
```

To rebuild without the cache:

```bash
docker build --no-cache -t unifi-network-app:latest .
```

---

## Running with Docker Compose

### Start (detached)

```bash
docker compose up -d
```

### View logs

```bash
# All services
docker compose logs -f

# UniFi only
docker compose logs -f unifi

# MongoDB only
docker compose logs -f mongo
```

### Stop

```bash
docker compose down
```

### Stop and remove volumes (⚠ destroys all data)

```bash
docker compose down -v
```

### Restart a single service

```bash
docker compose restart unifi
```

---

## Ports Reference

| Port | Protocol | Purpose |
|------|----------|---------|
| `8443` | TCP | **HTTPS Web UI & Controller API** (primary management interface) |
| `8080` | TCP | Device inform / adoption (HTTP) |
| `8880` | TCP | HTTP guest-portal redirect |
| `8843` | TCP | HTTPS guest-portal redirect |
| `3478` | UDP | STUN service (used for device communication) |
| `10001` | UDP | UniFi AP discovery (L2 broadcast) |
| `6789` | TCP | Mobile throughput test |

> **Firewall:** Ensure that ports `8443`, `8080`, `3478/udp`, and `10001/udp` are reachable from your UniFi devices.

---

## Volumes Reference

| Named Volume | Mount Path (container) | Purpose |
|---|---|---|
| `unifi-data` | `/usr/lib/unifi/data` | UniFi database, configuration, backups |
| `unifi-logs` | `/usr/lib/unifi/logs` | Application log files |
| `mongo-data` | `/data/db` | MongoDB data files |
| `mongo-config` | `/data/configdb` | MongoDB configuration files |

Volumes are managed by Docker and persist across container restarts. To find the physical location of a volume:

```bash
docker volume inspect unifi_unifi-data
```

### Backup

Back up the `unifi-data` volume regularly:

```bash
docker run --rm \
  -v unifi_unifi-data:/source:ro \
  -v "$(pwd)/backup":/backup \
  ubuntu:22.04 \
  tar czf /backup/unifi-data-$(date +%Y%m%d).tar.gz -C /source .
```

---

## Environment Variables

### UniFi service

| Variable | Default | Description |
|---|---|---|
| `MONGO_HOST` | `mongo` | Hostname of the MongoDB container |
| `MONGO_PORT` | `27017` | MongoDB port |
| `MONGO_DBNAME` | `unifi` | MongoDB database name |
| `MONGO_USER` | *(empty)* | MongoDB username. **Required** when MongoDB is configured with authentication (the default docker-compose.yml enables auth). |
| `MONGO_PASS` | *(empty)* | MongoDB password. **Required** when `MONGO_USER` is set. |
| `JVM_MAX_HEAP_SIZE` | `1024` | Maximum JVM heap in MB |

### MongoDB service

| Variable | Default | Description |
|---|---|---|
| `MONGO_INITDB_ROOT_USERNAME` | `unifi` | MongoDB root username |
| `MONGO_INITDB_ROOT_PASSWORD` | `unifi_secret` | MongoDB root password (change this!) |
| `MONGO_INITDB_DATABASE` | `unifi` | Initial database created on first run |

### Changing credentials

Edit your `.env` file (copy from `.env.example` if it doesn't exist yet) and update the password variables, then restart the stack:

```bash
cp .env.example .env   # first time only
# edit .env with your preferred editor
docker compose down
docker compose up -d
```

---

## First-Time Setup (Web UI)

1. Navigate to **https://\<host-ip\>:8443** in your browser.
2. Accept the self-signed TLS certificate warning (or install your own certificate later).
3. Follow the UniFi setup wizard:
   - Create or log in with your Ubiquiti account, **or** choose *Advanced Setup* for a local-only controller.
   - Set your site name, country and time zone.
   - Adopt discovered devices.
4. Access the full dashboard once the wizard is complete.

---

## Updating UniFi

Pull the latest UniFi package by rebuilding the image and recreating the container:

```bash
docker compose pull                     # update MongoDB image
docker compose build --no-cache unifi  # rebuild UniFi image
docker compose up -d                    # recreate containers
```

Your configuration and data are stored in named volumes and are preserved across updates.

---

## Troubleshooting

### Container exits immediately

Check the logs for startup errors:

```bash
docker compose logs unifi
```

Common causes:
- **Cannot reach MongoDB**: Ensure the `mongo` service is healthy before UniFi starts. Add a `healthcheck` or `depends_on` condition if needed.
- **Port already in use**: Check if another service is using `8443` or `8080` on the host.

### Cannot access the web UI

- Verify the container is running: `docker compose ps`
- Confirm the correct host IP/port: `docker compose port unifi 8443`
- Check host firewall rules allow inbound connections on `8443`.

### Devices cannot be adopted

- Ensure `8080/tcp` and `10001/udp` are reachable from the device's network segment.
- The controller and devices must be on the same L2 network **or** the device must be configured with the controller's IP via DHCP option 43 or SSH.

### Out of memory / JVM crashes

Increase `JVM_MAX_HEAP_SIZE` in `docker-compose.yml` (e.g., `2048` for 2 GB) and restart:

```bash
docker compose up -d
```

### MongoDB authentication errors

If you changed MongoDB credentials after the first run, the existing database still has the old credentials. You must drop the volume and reinitialise:

```bash
docker compose down -v
docker compose up -d
```

---

## Security Considerations

- **Never commit `.env`** — it is listed in `.gitignore`. Use `.env.example` as the template and keep real credentials only in `.env` on each host.
- **Change the default MongoDB password** — update `MONGO_ROOT_PASS` in your `.env` file before the first `docker compose up`.
- MongoDB is **not exposed** on a host port; it is only reachable within the `unifi-net` Docker bridge network.
- The container runs as **root** by design (required to bind to low-numbered ports and manage UniFi internals).
- Use a reverse proxy (e.g., Nginx, Traefik) in front of port `8443` to terminate TLS with a trusted certificate.

---

## License

This project is licensed under the [MIT License](LICENSE).

UniFi® is a registered trademark of Ubiquiti Inc. This project is not affiliated with or endorsed by Ubiquiti Inc.
