#!/usr/bin/env bash
# Checks every deploy template in this repo: syntax, schemas, the values each
# platform depends on, the README buttons, and that no secret or stray wording
# is committed. Prints every failure, then exits 1 if there was any.
#
# CHECK_STRICT=1 turns a missing optional tool into a failure (used in CI).
set -euo pipefail

cd "$(dirname "$0")/.."

STRICT="${CHECK_STRICT:-0}"
FAILURES=0

fail() {
  echo "FAIL: $*"
  FAILURES=$((FAILURES + 1))
}

ok() {
  echo "ok:   $*"
}

skip() {
  if [ "$STRICT" = "1" ]; then
    fail "$* (missing tool, CHECK_STRICT=1)"
  else
    echo "skip: $*"
  fi
}

have() {
  command -v "$1" >/dev/null 2>&1
}

# Files git would commit: tracked plus untracked, minus ignored.
FILES=()
while IFS= read -r -d '' f; do
  [ -f "$f" ] && FILES+=("$f")
done < <(git ls-files -z --cached --others --exclude-standard)

# Files the content scan reads. The check scripts hold the patterns themselves.
SCAN_FILES=()
for f in ${FILES[@]+"${FILES[@]}"}; do
  case "$f" in
    scripts/check.sh | scripts/check_buttons.py) ;;
    *) SCAN_FILES+=("$f") ;;
  esac
done

files_matching() {
  # Prints the files whose name matches one of the given glob patterns.
  local f pattern
  for f in ${FILES[@]+"${FILES[@]}"}; do
    for pattern in "$@"; do
      # shellcheck disable=SC2254
      case "$f" in
        $pattern)
          printf '%s\n' "$f"
          break
          ;;
      esac
    done
  done
}

# 1. Tools
echo "== tools"
TOOLS_OK=1
for tool in jq yq shellcheck python3; do
  if have "$tool"; then
    ok "$tool found"
  else
    fail "$tool is required"
    TOOLS_OK=0
  fi
done
if [ "$TOOLS_OK" = "0" ]; then
  echo "$FAILURES failure(s)"
  exit 1
fi

# 2. Parse
echo "== parse"
while IFS= read -r f; do
  if yq -e '.' "$f" >/dev/null 2>&1; then ok "$f parses"; else fail "$f: invalid YAML"; fi
done < <(files_matching '*.yaml' '*.yml')
while IFS= read -r f; do
  if jq -e . "$f" >/dev/null 2>&1; then ok "$f parses"; else fail "$f: invalid JSON"; fi
done < <(files_matching '*.json')
while IFS= read -r f; do
  if python3 -I -c 'import sys,tomllib; tomllib.load(open(sys.argv[1],"rb"))' "$f" >/dev/null 2>&1; then
    ok "$f parses"
  else
    fail "$f: invalid TOML"
  fi
done < <(files_matching '*.toml')

# 3. Shellcheck
echo "== shellcheck"
while IFS= read -r f; do
  if shellcheck -s bash "$f"; then ok "$f passes shellcheck"; else fail "$f: shellcheck"; fi
done < <(files_matching '*.sh')

# 4. Schemas
echo "== schemas"
if have check-jsonschema; then
  if check-jsonschema --schemafile https://render.com/schema/render.yaml.json render.yaml; then
    ok "render.yaml matches the Render schema"
  else
    fail "render.yaml: Render schema"
  fi
  WORKFLOWS=()
  while IFS= read -r f; do WORKFLOWS+=("$f"); done < <(files_matching '.github/workflows/*.yml' '.github/workflows/*.yaml')
  if [ "${#WORKFLOWS[@]}" -gt 0 ]; then
    if check-jsonschema --builtin-schema vendor.github-workflows "${WORKFLOWS[@]}"; then
      ok "workflows match the GitHub Actions schema"
    else
      fail "workflows: GitHub Actions schema"
    fi
  fi
else
  skip "check-jsonschema not found: Render and workflow schemas not checked"
fi
if have doctl && [ -n "${DIGITALOCEAN_ACCESS_TOKEN:-}" ]; then
  # Advisory: the button accepts some fields the CLI validator may not.
  if yq '.spec' .do/deploy.template.yaml | doctl apps spec validate --schema-only - >/dev/null; then
    ok ".do/deploy.template.yaml passes doctl validation"
  else
    echo "warn: .do/deploy.template.yaml: doctl validation failed (advisory)"
  fi
else
  echo "skip: doctl validation (needs doctl and DIGITALOCEAN_ACCESS_TOKEN)"
fi

# 5. Content asserts
echo "== content"
# The pinned Passflow release. render.yaml is read first; every other image
# reference in the repo must carry this same tag.
TAG_RE='^v[0-9]+\.[0-9]+\.[0-9]+$'
TAG="$(yq -r '.services[0].image.url' render.yaml 2>/dev/null | sed -n 's#^docker\.io/passflow/passflow:##p')"
if printf '%s' "$TAG" | grep -qE "$TAG_RE"; then
  ok "pinned release tag is $TAG (from render.yaml)"
else
  fail "render.yaml: services[0].image.url must be docker.io/passflow/passflow:vX.Y.Z, got tag '$TAG'"
fi
assert_yq() {
  local file="$1" expr="$2" what="$3"
  if yq -e "$expr" "$file" >/dev/null 2>&1; then
    ok "$file: $what"
  else
    fail "$file: $what"
  fi
}

RENDER=render.yaml
assert_yq "$RENDER" '.services[0].runtime == "image"' 'services[0].runtime is image'
assert_yq "$RENDER" ".services[0].image.url == \"docker.io/passflow/passflow:$TAG\"" "services[0].image.url is docker.io/passflow/passflow:$TAG"
assert_yq "$RENDER" '.services[0].healthCheckPath == "/ping"' 'services[0].healthCheckPath is /ping'
assert_yq "$RENDER" '(.services[0].autoDeployTrigger | tag) == "!!str" and .services[0].autoDeployTrigger == "off"' 'services[0].autoDeployTrigger is the string "off"'
assert_yq "$RENDER" '.databases[0].plan == "basic-256mb"' 'databases[0].plan is basic-256mb'
assert_yq "$RENDER" '[.services[0].envVars[] | select(.key == "PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS")] | length == 1' 'one PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS entry'
assert_yq "$RENDER" '.services[0].envVars[] | select(.key == "PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS") | .sync == false' 'PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS has sync: false'
assert_yq "$RENDER" '.services[0].envVars[] | select(.key == "PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS") | has("value") | not' 'PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS has no value'
assert_yq "$RENDER" '[.services[0].envVars[] | select(.key == "CLIENT_IP_HEADER") | .value] | join("\n") == "CF-Connecting-IP"' 'CLIENT_IP_HEADER is CF-Connecting-IP'
# Passflow reads CLIENT_IP_HEADER from v0.92.0 on.
IFS=. read -r tag_major tag_minor _ <<<"${TAG#v}"
if [ "$tag_major" -gt 0 ] || [ "$tag_minor" -ge 92 ]; then
  ok "$TAG reads CLIENT_IP_HEADER"
else
  fail "CLIENT_IP_HEADER needs v0.92.0 or newer, the pin is $TAG"
fi

DO=.do/deploy.template.yaml
do_env() {
  # Joined values equal the expected one only when exactly one entry has the key.
  printf '[.spec.services[0].envs[] | select(.key == "%s") | .value] | join("\\n") == "%s"' "$1" "$2"
}
assert_yq "$DO" '.spec.services[0].image.registry == "passflow" and .spec.services[0].image.repository == "passflow"' 'image is passflow/passflow'
assert_yq "$DO" ".spec.services[0].image.tag == \"$TAG\"" "image.tag is $TAG"
assert_yq "$DO" '.spec.services[0].health_check.http_path == "/ping"' 'health_check.http_path is /ping'
assert_yq "$DO" '.spec.services[0].http_port == 8765' 'http_port is 8765'
assert_yq "$DO" '.spec.databases[0].production == true' 'databases[0].production is true'
assert_yq "$DO" '.spec.databases[0].cluster_name == "passflow-db"' 'databases[0].cluster_name is passflow-db'
# shellcheck disable=SC2016
assert_yq "$DO" "$(do_env DATABASE_URL '${passflow-db.DATABASE_URL}')" 'DATABASE_URL is ${passflow-db.DATABASE_URL}'
# shellcheck disable=SC2016
assert_yq "$DO" "$(do_env PASSFLOW_PUBLIC_URL '${APP_URL}')" 'PASSFLOW_PUBLIC_URL is ${APP_URL}'
assert_yq "$DO" "$(do_env PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS '<REQUIRED>')" 'PASSFLOW_EMERGENCY_LOGIN_CREDENTIALS is <REQUIRED>'
assert_yq "$DO" "$(do_env CLIENT_IP_HEADER 'do-connecting-ip')" 'CLIENT_IP_HEADER is do-connecting-ip'
# Trusting a shared proxy network such as Cloudflare's lets any of its
# customers forge X-Forwarded-For, so no template sets TRUSTED_PROXY_IPS.
assert_yq "$RENDER" '[.services[].envVars[]? | select(.key == "TRUSTED_PROXY_IPS")] | length == 0' 'no TRUSTED_PROXY_IPS'
assert_yq "$DO" '[.spec.services[].envs[]? | select(.key == "TRUSTED_PROXY_IPS")] | length == 0' 'no TRUSTED_PROXY_IPS'

if jq -e '.framework == "container"' vercel/vercel.json >/dev/null 2>&1; then
  ok "vercel/vercel.json: framework is container"
else
  fail "vercel/vercel.json: framework must be container"
fi
if jq -e '.regions == ["iad1"]' vercel/vercel.json >/dev/null 2>&1; then
  ok "vercel/vercel.json: regions is [iad1]"
else
  fail "vercel/vercel.json: regions must be [iad1], next to the Neon region the README names"
fi
EXPECTED_DOCKERFILE="FROM passflow/passflow:$TAG
ENV PORT=80"
if [ -f vercel/Dockerfile ] && [ "$(cat vercel/Dockerfile)" = "$EXPECTED_DOCKERFILE" ]; then
  ok "vercel/Dockerfile: exactly FROM passflow/passflow:$TAG and ENV PORT=80"
else
  fail "vercel/Dockerfile: must be exactly FROM passflow/passflow:$TAG and ENV PORT=80"
fi
if [ -e Dockerfile ]; then
  fail "Dockerfile: no Dockerfile at the repo root (platform detection would pick it up)"
fi

FLY_ERRORS="$(python3 -I - fly/fly.toml "$TAG" <<'PY'
import sys, tomllib

with open(sys.argv[1], "rb") as fh:
    cfg = tomllib.load(fh)
errors = []
image = f"docker.io/passflow/passflow:{sys.argv[2]}"
if cfg.get("build", {}).get("image") != image:
    errors.append(f"build.image is not {image}")
if cfg.get("env", {}).get("CLIENT_IP_HEADER") != "Fly-Client-IP":
    errors.append("env.CLIENT_IP_HEADER is not Fly-Client-IP")
svc = cfg.get("http_service", {})
if svc.get("internal_port") != 8765:
    errors.append("http_service.internal_port is not 8765")
if not any(c.get("path") == "/ping" for c in svc.get("checks", [])):
    errors.append("no http_service.checks entry with path /ping")
if not any(r.get("policy") == "on-failure" for r in cfg.get("restart", [])):
    errors.append("no restart entry with policy on-failure")
print("\n".join(errors))
PY
)" || FLY_ERRORS="could not read fly/fly.toml"
if [ -z "$FLY_ERRORS" ]; then
  ok "fly/fly.toml: image, client IP header, port, /ping check and restart policy"
else
  while IFS= read -r line; do fail "fly/fly.toml: $line"; done <<<"$FLY_ERRORS"
fi

report_hits() {
  # report_hits <label>: reads file:line:match lines on stdin, one failure each.
  local label="$1" line count=0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    fail "$line: $label"
    count=$((count + 1))
  done
  [ "$count" -eq 0 ] && ok "no $label"
  return 0
}

image_refs() {
  # image_refs <grep flags>: every passflow/passflow:<tag>, plain or percent-encoded.
  [ "${#SCAN_FILES[@]}" -gt 0 ] || return 0
  grep -"$1"oiE 'passflow/passflow:[A-Za-z0-9._-]+|passflow%2Fpassflow%3A[A-Za-z0-9._%-]+' "${SCAN_FILES[@]}" || true
}

# No floating tag anywhere, plain or percent-encoded, nor a "tag: latest" line.
report_hits "passflow image on the latest tag" < <(
  [ "${#SCAN_FILES[@]}" -gt 0 ] || exit 0
  grep -HnoiE 'passflow/passflow:latest|passflow%2Fpassflow%3Alatest|^[[:space:]]*tag:[[:space:]]*["'"'"']?latest' "${SCAN_FILES[@]}" || true
)

# One release: every image reference carries the same tag as render.yaml.
other_tags() {
  # Prints the file:line:ref lines whose tag is not exactly $TAG.
  local line ref
  while IFS= read -r line; do
    ref="${line#*:*:}"
    case "$ref" in
      "passflow/passflow:$TAG" | "passflow%2Fpassflow%3A$TAG") ;;
      *) printf '%s\n' "$line" ;;
    esac
  done
}
report_hits "passflow image tag other than $TAG" < <(image_refs Hn | other_tags)
REF_COUNT="$(image_refs h | grep -c . || true)"
if [ "$REF_COUNT" -ge 6 ]; then
  ok "$REF_COUNT passflow image references found"
else
  fail "only $REF_COUNT passflow image references found, expected at least 6"
fi

# 6. Buttons
echo "== buttons"
if python3 -I scripts/check_buttons.py README.md "$TAG"; then
  ok "README.md buttons"
else
  fail "README.md buttons"
fi

# 7. Content grep
echo "== content scan"
report() {
  # report <label>: reads file:line:match lines on stdin, one failure each.
  local label="$1" line count=0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    fail "${line%%:*}:$(echo "$line" | cut -d: -f2): $label"
    count=$((count + 1))
  done
  [ "$count" -eq 0 ] && ok "no $label"
  return 0
}

scan() {
  # scan <grep flags> <regex>: prints file:line:match for every hit.
  local flags="$1" regex="$2"
  [ "${#SCAN_FILES[@]}" -gt 0 ] || return 0
  grep -Hno"$flags" -e "$regex" "${SCAN_FILES[@]}" || true
}

# Each scan runs through process substitution, so report counts failures in
# this shell and not in a pipeline subshell.
report "private key" < <(scan E '-----BEGIN [A-Z ]*PRIVATE KEY-----')

report "token" < <(scan E 'AKIA[0-9A-Z]{16}|tid_[A-Za-z0-9]{8,}|tsec_[A-Za-z0-9]{8,}|ghp_[A-Za-z0-9]{20,}|github_pat_|dop_v1_|rnd_[A-Za-z0-9]{10,}|xox[bp]-|sk_live_')

# A database URL with a password, unless the password is <password> or ${...}.
report "database URL with a password" < <(
  scan E 'postgres(ql)?://[^:/@[:space:]]+:[^@[:space:]]+@' |
    grep -vE '://[^:/@[:space:]]+:(<password>|\$\{[^@[:space:]]*)@$' || true
)

# email:password pairs, except the documented example.
report "email:password credential" < <(
  scan E '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}:[^[:space:]"'"'"'<>]+' |
    grep -vE ':you@example\.com:<password>$' || true
)

report "tracker link" < <(scan E 'linear\.app')

# Ticket-like ids, minus standard names such as SHA-256 or UTF-8.
report "ticket id" < <(
  scan E '\b[A-Z][A-Z0-9]{1,4}-[0-9]{1,5}\b' |
    grep -vE ':(SHA|AES|UTF|ISO|RFC|CVE|TLS|HTTP)-[0-9]+$' || true
)

report "\"open source\" wording (Passflow is source-available)" < <(scan iE 'open[- ]source')

echo
if [ "$FAILURES" -gt 0 ]; then
  echo "$FAILURES failure(s)"
  exit 1
fi
echo "all checks passed"
