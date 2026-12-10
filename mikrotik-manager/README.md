Generate Strong Secrets & Validate Your Compose Stack
Run this from your MikroTik Manager directory to generate hex/alphanumeric secrets (avoiding $ or quotes that could break shell/env interpolation) and verify docker compose config:

```bash
cat <<EOF > .env
TZ=America/Chicago
HTTPS_PROXY=
BIND_ADDRESS=
HTTP_PORT=80
HTTPS_PORT=443
ENABLE_IPV6=false

TLS_MODE=proxy
TRUSTED_PROXIES=
ACME_DOMAIN=
ACME_EMAIL=
ACME_SERVER=

CORS_ORIGIN=https://mikrotik.linuxpad.blog

PASSWORD_LOGIN=true
JWT_SECRET=$(openssl rand -hex 32)
ENCRYPTION_KEY=$(openssl rand -hex 32)
ENCRYPTION_KEY_PREVIOUS=

DB_PASSWORD=$(openssl rand -hex 24)

REDIS_PASSWORD=$(openssl rand -hex 24)
REDIS_MAXMEMORY=512mb

INFLUXDB_ADMIN_PASSWORD=$(openssl rand -hex 24)
INFLUXDB_TOKEN=$(openssl rand -hex 32)
INFLUXDB_ORG=mikrotik-manager
INFLUXDB_BUCKET=metrics

NETFLOW_BIND_ADDRESS=
NETFLOW_PORT=2055

POLLER_CONCURRENCY=12
POLLER_JOB_TIMEOUT_MS=45000
POLLER_INTERVAL_MS=10000
POLLER_JOB_RETENTION_SEC=3600
POLLER_JOB_RETENTION_COUNT=5000
POLLER_ROLE=all
EOF

docker compose config --quiet && echo "Compose configuration is valid."
```


Run this from your MikroTik Manager project directory to build/start the stack and verify that every service reaches a healthy state:

```bash
docker compose up -d  && docker compose ps
```

Watch Startup & Health Status
Because postgres, redis, and influxdb have healthchecks and backend waits on them (service_healthy) before nginx starts, it can take 30–60 seconds on first boot for all containers to report healthy:

```bash
# Watch container health statuses update live (press Ctrl+C to exit)
watch -n 2 'docker compose ps'

# Or check recent logs if any container stays unhealthy or restarts
docker compose logs --tail=50 postgres redis influxdb backend nginx
```

Expected healthy services: postgres, redis, influxdb, backend, and nginx should all show Up and (healthy) (the optional poller service only runs if you pass --profile workers).

First sign-in: Once healthy, access [https://mikrotik.linuxpad.blog](https://mikrotik.linuxpad.blog) through Traefik and sign in with the default `admin / admin` credentials, then change the password immediately.

Add my mikrotik switch: 192.168.1.126
## admin
## akwasi123