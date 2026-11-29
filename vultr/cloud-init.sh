#!/bin/bash
# Passflow on a Vultr server: Docker runs the image, Caddy serves it over https.
# Fill in the three values below, then paste the whole script as the server's
# Cloud-Init User-Data. Point DOMAIN's DNS A record at the server first.
set -euo pipefail

DOMAIN=""
DATABASE_URL=""
PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS=""

IMAGE="docker.io/passflow/passflow:latest"
CADDY_IMAGE="docker.io/library/caddy:2"
CONF_DIR="/etc/passflow"
NETWORK="passflow"

fail() {
  echo "passflow setup: $*" >&2
  exit 1
}

[ -n "$DOMAIN" ] || fail "DOMAIN is empty"
[ -n "$DATABASE_URL" ] || fail "DATABASE_URL is empty"
[ -n "$PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS" ] || fail "PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS is empty"
case "$DATABASE_URL" in
  postgres://* | postgresql://*) ;;
  *) fail "DATABASE_URL must start with postgres:// or postgresql://" ;;
esac
case "$DOMAIN" in
  *://* | */*) fail "DOMAIN is a host name only, such as auth.example.com" ;;
esac
case "$PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS" in
  *:*) ;;
  *) fail "PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS must be email:password" ;;
esac

if ! command -v docker >/dev/null 2>&1; then
  curl -fsSL https://get.docker.com | sh
fi
systemctl enable --now docker

umask 077
mkdir -p "$CONF_DIR"
cat >"$CONF_DIR/passflow.env" <<ENV
DATABASE_URL=$DATABASE_URL
PASSFLOW_PUBLIC_URL=https://$DOMAIN
PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS=$PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS
ENV
cat >"$CONF_DIR/Caddyfile" <<CADDY
$DOMAIN {
	reverse_proxy passflow:8765
}
CADDY
chmod 600 "$CONF_DIR/passflow.env"
chmod 644 "$CONF_DIR/Caddyfile"

if command -v ufw >/dev/null 2>&1; then
  ufw allow 22/tcp
  ufw allow 80/tcp
  ufw allow 443/tcp
fi

docker network inspect "$NETWORK" >/dev/null 2>&1 || docker network create "$NETWORK"
docker rm -f passflow caddy >/dev/null 2>&1 || true

docker run -d --name passflow --network "$NETWORK" --restart unless-stopped \
  --env-file "$CONF_DIR/passflow.env" "$IMAGE"

docker volume create caddy_data >/dev/null
docker run -d --name caddy --network "$NETWORK" --restart unless-stopped \
  -p 80:80 -p 443:443 -p 443:443/udp \
  -v "$CONF_DIR/Caddyfile:/etc/caddy/Caddyfile:ro" \
  -v caddy_data:/data \
  "$CADDY_IMAGE"

echo "passflow setup: done. Open https://$DOMAIN/adminpanel"
