#!/bin/bash
# Passflow on a Vultr server: Docker runs the image, Caddy serves it over https.
# Fill in the three values below, then paste the whole script as the server's
# Cloud-Init User-Data. Point DOMAIN's DNS A record at the server first.
# Needs Ubuntu LTS. Docker comes from the Ubuntu package docker.io.
#
# PASSFLOW_VALIDATE_ONLY=1 checks the three values, then exits without
# installing or changing anything.
set -euo pipefail
LC_ALL=C

DOMAIN=""
DATABASE_URL=""
PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS=""

IMAGE="docker.io/passflow/passflow:v0.100.1"
CADDY_IMAGE="docker.io/library/caddy:2.11.9"
CONF_DIR="/etc/passflow"
NETWORK="passflow"

fail() {
  echo "passflow setup: $*" >&2
  exit 1
}

# check_line NAME VALUE: the value is set, on one line, with no space at either end.
# Docker's --env-file keeps everything after = up to the end of the line, so a
# newline is the only way a value could add another variable.
check_line() {
  local name="$1" value="$2"
  [ -n "$value" ] || fail "$name is empty"
  case "$value" in
    *$'\n'* | *$'\r'*) fail "$name must be on one line" ;;
    [[:space:]]* | *[[:space:]]) fail "$name must not start or end with a space" ;;
  esac
}

# is_host_name NAME: letters, digits and hyphens in dot-separated labels of 1 to
# 63 characters, no hyphen at either end of a label, at least one dot, at most
# 253 characters, and a last label that is not all digits.
is_host_name() {
  local name="$1" rest label
  [ "${#name}" -le 253 ] || return 1
  case "$name" in
    *.*) ;;
    *) return 1 ;;
  esac
  case "$name" in
    *[!A-Za-z0-9.-]*) return 1 ;;
  esac
  rest="$name"
  while :; do
    label="${rest%%.*}"
    [ -n "$label" ] && [ "${#label}" -le 63 ] || return 1
    case "$label" in
      -* | *-) return 1 ;;
    esac
    if [ "$rest" = "$label" ]; then
      case "$label" in
        *[!0-9]*) ;;
        *) return 1 ;;
      esac
      return 0
    fi
    rest="${rest#*.}"
  done
}

# has_tls_sslmode URL: the query sets sslmode to require, verify-ca or
# verify-full, and sets no other sslmode.
has_tls_sslmode() {
  local url="$1" query param found=0
  local -a params
  case "$url" in
    *\?*) ;;
    *) return 1 ;;
  esac
  query="${url#*\?}"
  query="${query%%#*}"
  IFS='&' read -r -a params <<<"$query"
  for param in ${params[@]+"${params[@]}"}; do
    case "$param" in
      sslmode=require | sslmode=verify-ca | sslmode=verify-full) found=1 ;;
      sslmode=*) return 1 ;;
    esac
  done
  [ "$found" = 1 ]
}

validate() {
  check_line DOMAIN "$DOMAIN"
  check_line DATABASE_URL "$DATABASE_URL"
  check_line PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS "$PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS"

  is_host_name "$DOMAIN" ||
    fail "DOMAIN must be a host name only, such as auth.example.com (no https://, path or port)"

  case "$DATABASE_URL" in
    postgres://* | postgresql://*) ;;
    *) fail "DATABASE_URL must start with postgres:// or postgresql://" ;;
  esac
  has_tls_sslmode "$DATABASE_URL" ||
    fail "DATABASE_URL must have sslmode=require (or verify-ca, verify-full) in its query"

  case "$PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS" in
    *,*) fail "PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS must not contain a comma" ;;
    ?*:?*) ;;
    *) fail "PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS must be email:password" ;;
  esac
}

validate
if [ "${PASSFLOW_VALIDATE_ONLY:-}" = "1" ]; then
  echo "passflow setup: values are valid"
  exit 0
fi

command -v apt-get >/dev/null 2>&1 || fail "this script needs Ubuntu LTS (apt-get not found)"

if ! command -v docker >/dev/null 2>&1; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update
  apt-get install -y docker.io
fi
systemctl enable --now docker

umask 077
mkdir -p "$CONF_DIR"
printf '%s\n' \
  "DATABASE_URL=$DATABASE_URL" \
  "PASSFLOW_PUBLIC_URL=https://$DOMAIN" \
  "PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS=$PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS" \
  >"$CONF_DIR/passflow.env"
printf '%s {\n\treverse_proxy passflow:8765\n}\n' "$DOMAIN" >"$CONF_DIR/Caddyfile"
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
