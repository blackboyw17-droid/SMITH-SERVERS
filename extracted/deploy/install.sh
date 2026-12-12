#!/usr/bin/env bash
set -Eeuo pipefail

readonly REPOSITORY_URL="https://github.com/blackboyw17-droid/SMITH-SERVERS.git"
readonly INSTALL_DIR="/opt/smith-servers"
readonly ENV_FILE="${INSTALL_DIR}/.env"
readonly SERVICE_NAME="smith-servers"

DOMAIN=""
ACME_EMAIL=""
UPDATE=0

usage() {
  cat <<'EOF'
Usage:
  sudo bash install.sh [--domain DOMAIN] [--email EMAIL]
  sudo bash install.sh --update

Initial installation needs a DNS name pointing to this VPS and an email
address for HTTPS certificate notifications. Updates preserve .env and data.
EOF
}

fail() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

while (($#)); do
  case "$1" in
    --domain)
      (($# >= 2)) || fail "--domain needs a value"
      DOMAIN="$2"
      shift 2
      ;;
    --email)
      (($# >= 2)) || fail "--email needs a value"
      ACME_EMAIL="$2"
      shift 2
      ;;
    --update)
      UPDATE=1
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      fail "Unknown option: $1"
      ;;
  esac
done

[[ "${EUID}" -eq 0 ]] || fail "Run with sudo or as root."
[[ -r /etc/os-release ]] || fail "Cannot identify this Linux distribution."
[[ -x "$(command -v systemctl || true)" ]] || fail "systemd is required."

. /etc/os-release
case "${ID:-}" in
  debian|ubuntu) ;;
  *) fail "This installer supports Debian and Ubuntu only." ;;
esac

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y \
  ca-certificates curl gnupg git rsync openssl

install_docker_repository() {
  local architecture codename
  architecture="$(dpkg --print-architecture)"
  codename="${VERSION_CODENAME:-${UBUNTU_CODENAME:-}}"
  [[ -n "$codename" ]] || fail "Could not determine the Debian/Ubuntu codename."

  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL "https://download.docker.com/linux/${ID}/gpg" \
    -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/%s %s stable\n' \
    "$architecture" "$ID" "$codename" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update
  DEBIAN_FRONTEND=noninteractive apt-get install -y \
    docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
}

if ! command -v docker >/dev/null 2>&1 || ! docker compose version >/dev/null 2>&1; then
  install_docker_repository
fi
systemctl enable --now docker
docker compose version >/dev/null || fail "Docker Compose v2 is unavailable."

if ((UPDATE == 0)) && [[ ! -f "$ENV_FILE" ]]; then
  if [[ -z "$DOMAIN" ]]; then
    read -r -p "Public DNS name pointing to this VPS (example.com): " DOMAIN
  fi
  if [[ -z "$ACME_EMAIL" ]]; then
    read -r -p "Email for HTTPS certificate notifications: " ACME_EMAIL
  fi
  [[ "$DOMAIN" =~ ^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$ ]] \
    || fail "Provide a valid public domain name, not an IP address."
  [[ "$ACME_EMAIL" =~ ^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$ ]] \
    || fail "Provide a valid email address."
fi

temporary_directory="$(mktemp -d)"
trap 'rm -rf "$temporary_directory"' EXIT
GIT_TERMINAL_PROMPT=0 git clone --quiet --depth 1 "$REPOSITORY_URL" \
  "${temporary_directory}/repository"
SOURCE_DIR="${temporary_directory}/repository/extracted"
[[ -f "${SOURCE_DIR}/server/Dockerfile" ]] || fail "Server source files were not found."

install -d -m 0755 "$INSTALL_DIR"
rsync -a \
  --exclude='/.env' \
  --exclude='/backups/***' \
  --exclude='/data/***' \
  "${SOURCE_DIR}/" "${INSTALL_DIR}/"
install -d -m 0750 "${INSTALL_DIR}/backups"
chmod 0755 "${INSTALL_DIR}/deploy/install.sh"

if [[ ! -f "$ENV_FILE" ]]; then
  ((UPDATE == 0)) || fail "Cannot update: ${ENV_FILE} does not exist."
  umask 077
  POSTGRES_PASSWORD="$(openssl rand -hex 32)"
  OWNER_API_KEY="$(openssl rand -hex 48)"
  APP_SECRET="$(openssl rand -hex 48)"
  cat > "$ENV_FILE" <<EOF
APP_NAME=SMITH PRIVATE SERVER
APP_ENV=production
HOST=0.0.0.0
PORT=8000
OWNER_API_KEY=${OWNER_API_KEY}
APP_SECRET=${APP_SECRET}
POSTGRES_PASSWORD=${POSTGRES_PASSWORD}
DATABASE_URL=postgresql+psycopg://smith:${POSTGRES_PASSWORD}@db:5432/smith
REDIS_URL=redis://redis:6379/0
AI_MODE=disabled
AI_PROVIDER=none
SMITH_DOMAIN=${DOMAIN}
ACME_EMAIL=${ACME_EMAIL}
EOF
  chmod 0600 "$ENV_FILE"
fi

read_env_value() {
  local key="$1"
  sed -n "s/^${key}=//p" "$ENV_FILE" | head -n 1
}

configured_domain="$(read_env_value SMITH_DOMAIN)"
configured_email="$(read_env_value ACME_EMAIL)"
[[ -n "$configured_domain" ]] || fail "SMITH_DOMAIN is missing from ${ENV_FILE}."
[[ -n "$configured_email" ]] || fail "ACME_EMAIL is missing from ${ENV_FILE}."
[[ "$configured_domain" =~ ^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$ ]] \
  || fail "SMITH_DOMAIN in ${ENV_FILE} is invalid."
if [[ -n "$DOMAIN" && "$DOMAIN" != "$configured_domain" ]]; then
  fail "The existing domain is preserved. Edit ${ENV_FILE} to change it."
fi
if [[ -n "$ACME_EMAIL" && "$ACME_EMAIL" != "$configured_email" ]]; then
  fail "The existing email is preserved. Edit ${ENV_FILE} to change it."
fi
chmod 0600 "$ENV_FILE"

cat > "${INSTALL_DIR}/deploy/Caddyfile" <<'EOF'
{
	email {$ACME_EMAIL}
}

{$SMITH_DOMAIN} {
	encode zstd gzip
	header X-Content-Type-Options nosniff
	reverse_proxy api:8000
}
EOF

cat > "/etc/systemd/system/${SERVICE_NAME}.service" <<EOF
[Unit]
Description=SMITH-SERVERS application stack
Requires=docker.service
After=docker.service network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
WorkingDirectory=${INSTALL_DIR}
ExecStart=/usr/bin/docker compose --env-file .env --profile https -f deploy/docker-compose.yml up --build --remove-orphans -d
ExecStop=/usr/bin/docker compose --env-file .env --profile https -f deploy/docker-compose.yml down
TimeoutStartSec=0

[Install]
WantedBy=multi-user.target
EOF

cat > /usr/local/bin/smith-update <<EOF
#!/usr/bin/env bash
set -Eeuo pipefail
if [[ "\${EUID}" -ne 0 ]]; then
  exec sudo /usr/local/bin/smith-update "\$@"
fi
temporary_installer="\$(mktemp)"
trap 'rm -f "\$temporary_installer"' EXIT
cp ${INSTALL_DIR}/deploy/install.sh "\$temporary_installer"
bash "\$temporary_installer" --update
EOF

cat > /usr/local/bin/smith-monitor <<EOF
#!/usr/bin/env bash
set -Eeuo pipefail
if [[ "\${EUID}" -ne 0 ]]; then
  exec sudo /usr/local/bin/smith-monitor "\$@"
fi
cd ${INSTALL_DIR}
docker compose --env-file .env --profile https -f deploy/docker-compose.yml ps
mapfile -t containers < <(docker compose --env-file .env --profile https -f deploy/docker-compose.yml ps -q)
if (("\${#containers[@]}" > 0)); then
  printf '\\nContainer resource usage:\\n'
  docker stats --no-stream "\${containers[@]}"
fi
printf '\\nSystemd service: '
systemctl is-active ${SERVICE_NAME}.service || true
EOF

cat > /usr/local/bin/smith-logs <<EOF
#!/usr/bin/env bash
set -Eeuo pipefail
if [[ "\${EUID}" -ne 0 ]]; then
  exec sudo /usr/local/bin/smith-logs "\$@"
fi
cd ${INSTALL_DIR}
exec docker compose --env-file .env --profile https -f deploy/docker-compose.yml logs --follow --tail=100 "\$@"
EOF
chmod 0755 /usr/local/bin/smith-update /usr/local/bin/smith-monitor /usr/local/bin/smith-logs

if command -v ufw >/dev/null 2>&1 && ufw status | grep -q '^Status: active'; then
  ufw allow 80/tcp
  ufw allow 443/tcp
  ufw allow 443/udp
fi

cd "$INSTALL_DIR"
docker compose --env-file .env --profile https -f deploy/docker-compose.yml config --quiet
systemctl daemon-reload
systemctl enable "$SERVICE_NAME.service"
systemctl restart "$SERVICE_NAME.service"

cat <<EOF

SMITH-SERVERS is installed.
HTTPS URL: https://${configured_domain}
Health check: https://${configured_domain}/health
Owner API key (keep private): sudo grep '^OWNER_API_KEY=' ${ENV_FILE}
Monitor containers: sudo smith-monitor
Follow logs: sudo smith-logs
Update without replacing settings or database volumes: sudo smith-update

For HTTPS to work, DNS must point ${configured_domain} to this VPS and ports
80/tcp and 443/tcp must be reachable. The API key must never be embedded in
a public APK.
EOF
