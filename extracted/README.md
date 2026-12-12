# SMITH PRIVATE SERVER

Private, single-owner backend for the SMITH AI project.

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
- A domain name pointing to the VPS
- HTTPS termination via a reverse proxy (Caddy can be added in the production deployment)
- A strong generated `OWNER_API_KEY` and `APP_SECRET`

## Quick start (development)
1. Copy `.env.example` to `.env`.
2. Generate secrets:
   - `python -c "import secrets; print(secrets.token_urlsafe(48))"`
   - Generate a different value for each secret.
3. Set `OWNER_API_KEY` and `APP_SECRET` in `.env`.
4. Run `docker compose -f deploy/docker-compose.yml up --build`.
5. Check `GET /health` and authenticated `GET /v1/server/status`.

For local testing only, the API listens on `127.0.0.1:8000` when run directly. Do not expose the development server directly to the public internet.

## API authentication
Send `X-Owner-Key: <OWNER_API_KEY>` for `/v1/*` routes. Keep this key private; do not embed it in a public APK. The future Android app should use a proper login/session flow and store short-lived credentials using Android Keystore.

## Initial endpoints
- `GET /health` — liveness check
- `GET /v1/server/status` — authenticated service status
- `GET /v1/settings/ai` — authenticated AI policy
- `PUT /v1/settings/ai` — authenticated AI policy update (owner key required)

## Production checklist
- Put the API behind HTTPS (reverse proxy / TLS).
- Restrict SSH to key-based access and firewall rules.
- Do not commit `.env`, database files, tokens, or backups.
- Add rate limiting at the reverse proxy.
- Configure encrypted off-site backups and test restoration.
- Add MFA/session-based login before shipping the Android control app.
- Add monitoring and alerting.
- Pin and regularly update dependency versions after testing.

## Owner-only policy
This starter uses one owner API key as a bootstrap mechanism. It intentionally does not implement public registration or multiple user accounts. For production Android use, replace bootstrap-key access with owner login, MFA, short-lived access tokens, refresh-token rotation, device revocation, and audit events.
