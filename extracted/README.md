# SMITH PRIVATE SERVER

Private, single-owner backend for the SMITH AI project.

## One-command VPS installation

The installer supports Debian 12 and Ubuntu 22.04/24.04 with systemd. Before
installing, point a public DNS name at the VPS and allow inbound TCP ports 80
and 443 (plus UDP 443 for HTTP/3). The installer requests that domain name and
an email address for HTTPS certificate notifications.

Download and run the installer as root:

```bash
curl -fsSLo /tmp/smith-install.sh \
  https://raw.githubusercontent.com/blackboyw17-droid/SMITH-SERVERS/main/extracted/deploy/install.sh
sudo bash /tmp/smith-install.sh
```

Or provide the domain and email non-interactively:

```bash
sudo bash /tmp/smith-install.sh --domain smith.example.com --email admin@example.com
```

The installer installs Docker Engine and Compose, generates private credentials
in `/opt/smith-servers/.env`, configures Caddy for automatic HTTPS, and enables
the `smith-servers` systemd service. The API is not exposed directly on a
public port; Caddy forwards HTTPS traffic to it. Do not copy the owner API key
into a public APK.

Useful operator commands:

```bash
sudo smith-monitor
sudo smith-logs
sudo smith-update
sudo journalctl -u smith-servers.service
```

`smith-update` fetches the latest repository version and rebuilds/restarts the
services. It leaves `.env`, Docker database volumes, and the `backups` folder
untouched. Never use `docker compose down -v` if you want to retain database
data.

The authenticated `GET /v1/server/metrics` endpoint reports API-container
process and filesystem usage. `smith-monitor` shows resource usage for all
containers, including PostgreSQL, Redis, and Caddy. Container logs are emitted
as JSON and rotated automatically.

## Architecture
- `server/`: FastAPI backend (runs on a private VPS)
- `android/`: reserved for the separate Kotlin Android control app
- `deploy/`: Docker Compose deployment files
- `tests/`: backend smoke tests

The Android app is an administration client. The VPS hosts the actual server and remains online independently of the phone.

## Important scope
This is a secure foundation/starter release, not a finished autonomous AI model. The AI provider layer is deliberately disabled until the owner configures an approved local model or explicitly approved external provider. No Gemini provider is configured or selected automatically.

## Requirements
- Docker Engine + Docker Compose plugin on the VPS
- A public domain name pointing to the VPS for automatic HTTPS
- A strong generated `OWNER_API_KEY` and `APP_SECRET`

## Quick start (development)
1. Copy `.env.example` to `.env`.
2. Generate secrets:
   - `python -c "import secrets; print(secrets.token_urlsafe(48))"`
   - Generate a different value for each secret.
3. Set `OWNER_API_KEY` and `APP_SECRET` in `.env`.
4. Run `docker compose --env-file .env -f deploy/docker-compose.yml up --build`.
5. Check `http://127.0.0.1:8000/health` and authenticated
   `http://127.0.0.1:8000/v1/server/status`.

The development API port is bound to localhost only. Do not expose the
development server directly to the public internet. The production installer
starts the optional Caddy service with the `https` Compose profile.

## API authentication
Send `X-Owner-Key: <OWNER_API_KEY>` for `/v1/*` routes. Keep this key private; do not embed it in a public APK. The future Android app should use a proper login/session flow and store short-lived credentials using Android Keystore.

## Initial endpoints
- `GET /health` — liveness check
- `GET /v1/server/status` — authenticated service status
- `GET /v1/server/metrics` — authenticated API container resource metrics
- `GET /v1/settings/ai` — authenticated AI policy
- `PUT /v1/settings/ai` — authenticated AI policy update (owner key required)

## Production checklist
- Verify DNS, firewall rules, HTTPS certificate issuance, and renewal after installation.
- Restrict SSH to key-based access and firewall rules.
- Do not commit `.env`, database files, tokens, or backups.
- Add rate limiting at the reverse proxy.
- Configure encrypted off-site backups and test restoration.
- Add MFA/session-based login before shipping the Android control app.
- Configure off-host monitoring and alerting.
- Pin and regularly update dependency versions after testing.

## Owner-only policy
This starter uses one owner API key as a bootstrap mechanism. It intentionally does not implement public registration or multiple user accounts. For production Android use, replace bootstrap-key access with owner login, MFA, short-lived access tokens, refresh-token rotation, device revocation, and audit events.
