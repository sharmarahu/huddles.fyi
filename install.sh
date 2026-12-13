#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Huddle Self-Hosted — installer and manager (one file).
#
# Install:
#   ./install.sh --email you@company.com [--license HUDDLE1.…] [--dir ~/huddle]
#                [--domain huddle.example.com] [--demo] [--offline]
#
# The installer creates the install folder (default ./huddle) with compose.yaml,
# .env and a copy of itself named `huddle`. Manage Huddle from that folder:
#
#   ./huddle status                  containers, health and licence
#   ./huddle start | stop | restart
#   ./huddle logs                    follow the application log
#   ./huddle credentials             show the super user's sign-in email and password
#   ./huddle backup [--list]         consistent backup, copied to ./backups
#   ./huddle restore <file> [--yes]  replace all data with a backup
#   ./huddle cert <fullchain.pem> <privkey.pem> | --internal
#   ./huddle trust-cert              trust the local certificate authority
#   ./huddle license [HUDDLE1.…]     show, or install, the licence
#   ./huddle demo                    load the read-only sample company
#   ./huddle upgrade <version>       back up, then move to another release
#   ./huddle uninstall [--delete-data]
#
# Requirements: Docker with Compose v2, ports 80 and 443 free, 2 GB of memory.
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

HUDDLE_VERSION_DEFAULT="1.0.0"
# Docker Hub namespace the images are published under (public). For images
# built on this machine, set HUDDLE_RUNTIME_IMAGE and HUDDLE_CADDY_IMAGE
# instead and pass --offline.
HUDDLE_IMAGE_NAMESPACE="${HUDDLE_IMAGE_NAMESPACE:-sharmarahu}"

# Keep Docker Compose's progress output out of the way; image pulls show it.
export COMPOSE_PROGRESS="${COMPOSE_PROGRESS:-quiet}"

say()  { printf '%s\n' "$*"; }
step() { printf '• %s\n' "$*"; }
die()  { printf '%s\n' "$*" >&2; exit 1; }

# ── Files the installer writes ───────────────────────────────────────────────

write_compose() {
cat > compose.yaml <<'EOF'
# Huddle Self-Hosted. Written by the installer: manage it with ./huddle.
# Settings come from .env next to this file.
name: huddle

x-logging: &logging
  # Rotate container logs so they cannot fill the disk (5 x 20 MB per service).
  driver: json-file
  options: { max-size: '20m', max-file: '5' }

services:
  runtime:
    image: ${HUDDLE_RUNTIME_IMAGE}
    env_file: .env
    environment:
      HUDDLE_DATA_DIR: /data
      HUDDLE_TEI_URL: ${HUDDLE_TEI_URL:-}
    volumes:
      - huddle-data:/data
      - huddle-backups:/backups
    expose:
      - '8787'
    restart: unless-stopped
    init: true
    read_only: true
    tmpfs: ['/tmp:size=256m']
    cap_drop: [ALL]
    security_opt: ['no-new-privileges:true']
    mem_limit: ${HUDDLE_MEMORY_LIMIT:-2g}
    logging: *logging

  caddy:
    image: ${HUDDLE_CADDY_IMAGE}
    environment:
      HUDDLE_DOMAIN: ${HUDDLE_DOMAIN:-huddles.localhost}
      HUDDLE_UPSTREAM: runtime:8787
      # internal: certificates from Caddy's own local CA. Own certificate:
      # ./huddle cert fullchain.pem privkey.pem
      HUDDLE_TLS: ${HUDDLE_TLS:-internal}
    ports:
      - '${HUDDLE_BIND_ADDRESS:-127.0.0.1}:443:443'
      - '${HUDDLE_BIND_ADDRESS:-127.0.0.1}:80:80'
    volumes:
      - caddy-data:/data
      - caddy-config:/config
    depends_on:
      runtime:
        condition: service_healthy
    restart: unless-stopped
    read_only: true
    tmpfs: ['/tmp']
    cap_drop: [ALL]
    cap_add: [NET_BIND_SERVICE]
    security_opt: ['no-new-privileges:true']
    mem_limit: 256m
    logging: *logging

  # Optional offline search embeddings (about 1.5 GB download):
  #   docker compose --profile embeddings up -d, then HUDDLE_TEI_URL=http://embeddings:80 in .env
  embeddings:
    image: ghcr.io/huggingface/text-embeddings-inference:cpu-1.9.4
    command: ['--model-id', 'BAAI/bge-base-en-v1.5']
    volumes:
      - embeddings-cache:/data
    profiles: ['embeddings']
    restart: unless-stopped
    security_opt: ['no-new-privileges:true']
    logging: *logging

volumes:
  huddle-data:
  huddle-backups:
  caddy-data:
  caddy-config:
  embeddings-cache:
EOF
}

write_env() {
cat > .env <<'EOF'
# Huddle Self-Hosted settings. After a change: ./huddle restart

# ── Images ────────────────────────────────────────────────────────────────────
HUDDLE_RUNTIME_IMAGE=
HUDDLE_CADDY_IMAGE=

# ── Licence ───────────────────────────────────────────────────────────────────
# Starts with HUDDLE1. Without one: 30-day evaluation, 3 companies, 10 seats.
HUDDLE_LICENSE=

# ── Super user ────────────────────────────────────────────────────────────────
# Signs in on the main domain, creates companies, manages plans and seats.
SUPER_USER_EMAIL=admin@localhost
SUPER_USER_NAME=Administrator
# Empty = a strong password is generated on first start (the installer prints it).
SUPER_USER_PASSWORD=

# ── Address ───────────────────────────────────────────────────────────────────
# Companies get <company>.<domain>. *.localhost works in Chrome, Edge and
# Firefox with no DNS setup. For a server, use a domain with a wildcard record.
HUDDLE_DOMAIN=huddles.localhost
# 127.0.0.1 = this machine only. 0.0.0.0 = reachable from your network.
HUDDLE_BIND_ADDRESS=127.0.0.1

# ── TLS ───────────────────────────────────────────────────────────────────────
# internal = local certificate authority (./huddle trust-cert). Set by ./huddle cert.
HUDDLE_TLS=internal

# ── Resources and backups ─────────────────────────────────────────────────────
HUDDLE_MEMORY_LIMIT=2g
# Automatic backups into the huddle-backups volume (off | daily), and how many to keep.
HUDDLE_BACKUP_SCHEDULE=daily
HUDDLE_BACKUP_KEEP=7

# ── AI (optional) ─────────────────────────────────────────────────────────────
# Funds AI for the super user's own workspace. Each company can instead
# connect its own model key in Settings → Your own AI models.
DEEPSEEK_API_KEY=
# Search embeddings: the bundled model (see compose.yaml) or Cloudflare Workers AI.
HUDDLE_TEI_URL=
CF_AI_ACCOUNT_ID=
CF_AI_API_TOKEN=

# ── Email (optional) ──────────────────────────────────────────────────────────
# Without a key, all email is kept in the local mailbox at https://mail.<domain>/.
RESEND_API_KEY=
RESEND_FROM=

# ── Sign-in providers (optional) ──────────────────────────────────────────────
GOOGLE_CLIENT_ID=
GOOGLE_CLIENT_SECRET=
MICROSOFT_CLIENT_ID=
MICROSOFT_CLIENT_SECRET=

# ── GitHub App (optional) ─────────────────────────────────────────────────────
GITHUB_APP_ID=
GITHUB_APP_SLUG=
GITHUB_APP_PRIVATE_KEY=
GITHUB_APP_WEBHOOK_SECRET=

# ── Workspace defaults ────────────────────────────────────────────────────────
# Self-serve trial workspaces (on|off), their length, seats and AI credits.
TRIALS_ENABLED=on
TRIAL_DAYS=30
TRIAL_SEATS=10
TRIAL_CREDITS=500
# Default timezone for new companies (IANA name, e.g. Europe/Berlin).
HUDDLE_TIMEZONE=UTC
EOF
chmod 600 .env
}

# ── Helpers ──────────────────────────────────────────────────────────────────

env_get() { grep -E "^$1=" .env 2>/dev/null | tail -1 | cut -d= -f2- || true; }
env_set() { # key value
  if grep -qE "^$1=" .env; then
    local tmp; tmp="$(mktemp)"
    awk -v k="$1" -v v="$2" 'BEGIN{FS=OFS="="} $1==k {print k "=" v; next} {print}' .env > "$tmp" && cat "$tmp" > .env && rm -f "$tmp"
  else
    printf '%s=%s\n' "$1" "$2" >> .env
  fi
}
domain() { local d; d="$(env_get HUDDLE_DOMAIN)"; printf '%s' "${d:-huddles.localhost}"; }
https_get() { curl -fsSk --resolve "$(domain):443:127.0.0.1" "https://$(domain)$1" 2>/dev/null; }

need_docker() {
  command -v docker >/dev/null || die "Docker is required: https://docs.docker.com/get-docker/"
  docker compose version >/dev/null 2>&1 || die "Docker Compose v2 is required."
  docker info >/dev/null 2>&1 || die "Docker is not running. Start Docker and try again."
}
need_install() { [[ -f compose.yaml && -f .env ]] || die "No Huddle installation here. Run ./install.sh first, or cd into the install folder."; }

wait_healthy() {
  local i
  for i in $(seq 1 60); do
    if https_get /api/health >/dev/null; then return 0; fi
    sleep 3
  done
  return 1
}

# Pull both images; on failure, say whether the version does not exist or
# this Docker account has no access.
pull_images() {
  local log; log="$(mktemp)"
  if COMPOSE_PROGRESS=plain docker compose pull runtime caddy >"$log" 2>&1; then rm -f "$log"; return 0; fi
  if grep -qiE "manifest unknown|not found" "$log"; then
    say "Release not found: $(env_get HUDDLE_RUNTIME_IMAGE) or $(env_get HUDDLE_CADDY_IMAGE) is not published." >&2
    say "Check the version with your provider (install with --version x.y.z)." >&2
  elif grep -qiE "denied|unauthorized|authentication required" "$log"; then
    say "Docker Hub refused the download. Check this machine's internet access, or run" >&2
    say "'docker logout' if Docker is signed in to an account that is blocked from these images." >&2
  else
    tail -5 "$log" >&2
  fi
  rm -f "$log"; return 1
}

credentials() { docker compose exec -T runtime cat /data/admin-credentials.json 2>/dev/null || true; }
json_field() { sed -n "s/.*\"$1\": *\"\\([^\"]*\\)\".*/\\1/p"; }

license_line() {
  local lic; lic="$(https_get /__huddle/license || true)"
  local st ex; st="$(printf '%s' "$lic" | sed -n 's/.*"status":"\([a-z]*\)".*/\1/p')"
  ex="$(printf '%s' "$lic" | sed -n 's/.*"expires":"\([0-9-]*\)T.*/\1/p')"
  printf '%s%s' "${st:-unknown}" "${ex:+, until $ex}"
}

seed_demo() {
  step "Loading the sample company (https://demo.$(domain)/)…"
  docker compose stop runtime >/dev/null
  local out rc=0
  out="$(docker compose run --rm --no-deps runtime node runtime/seed-demo.mjs 2>&1)" || rc=$?
  docker compose up -d >/dev/null
  wait_healthy || die "Huddle did not come back after loading the sample company. See: ./huddle logs"
  if [[ "$rc" != 0 ]]; then
    printf '%s\n' "$out" | tail -5 >&2
    die "Could not load the sample company (Huddle itself is running)."
  fi
  printf '%s\n' "$out" | sed -n 's/^\[seed-demo\] */  /p' | grep -v -E '^  open https' || true
}

# ── Commands ─────────────────────────────────────────────────────────────────

cmd_install() {
  local dir="./huddle" email="" dom="" license="" demo=0 offline=0 version="$HUDDLE_VERSION_DEFAULT" version_given=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dir) dir="${2:?--dir needs a folder}"; shift 2 ;;
      --email) email="${2:-}"; shift 2 ;;
      --domain) dom="${2:-}"; shift 2 ;;
      --license) license="${2:-}"; shift 2 ;;
      --version) version="${2:?--version needs a value}"; version_given=1; shift 2 ;;
      --demo) demo=1; shift ;;
      --offline) offline=1; shift ;;
      *) die "Unknown option: $1 (see the top of this script)" ;;
    esac
  done
  need_docker
  local self; self="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
  mkdir -p "$dir"; cd "$dir"
  say "Huddle Self-Hosted $version → $(pwd)"

  if [[ -f .env ]]; then
    step "Keeping the existing settings (.env)"
  else
    write_env
    if [[ -z "$email" && -t 0 ]]; then read -r -p "Super user email (Enter for admin@localhost): " email || true; fi
    email="$(printf '%s' "${email:-admin@localhost}" | tr '[:upper:]' '[:lower:]')"
    printf '%s' "$email" | grep -Eq '^[a-z0-9._%+-]{1,64}@[a-z0-9-]+(\.[a-z0-9-]+)*$' || { rm -f .env; die "\"$email\" is not a plain email address."; }
    env_set SUPER_USER_EMAIL "$email"
    [[ -n "$dom" ]] && env_set HUDDLE_DOMAIN "$dom"
    step "Wrote settings (super user: $email)"
  fi
  # Image names: given explicitly, else kept from an existing install (unless
  # --version asks for another release), else this installer's release.
  local rt_img="${HUDDLE_RUNTIME_IMAGE:-}" cy_img="${HUDDLE_CADDY_IMAGE:-}"
  if [[ -z "$rt_img" && "$version_given" == 0 ]]; then rt_img="$(env_get HUDDLE_RUNTIME_IMAGE)"; fi
  if [[ -z "$cy_img" && "$version_given" == 0 ]]; then cy_img="$(env_get HUDDLE_CADDY_IMAGE)"; fi
  env_set HUDDLE_RUNTIME_IMAGE "${rt_img:-$HUDDLE_IMAGE_NAMESPACE/huddle-runtime:$version}"
  env_set HUDDLE_CADDY_IMAGE "${cy_img:-$HUDDLE_IMAGE_NAMESPACE/huddle-caddy:$version}"
  if [[ -n "$license" ]]; then
    [[ "$license" == HUDDLE1.* ]] || die "That does not look like a Huddle licence (it starts with HUDDLE1.)."
    env_set HUDDLE_LICENSE "$license"; step "Licence installed"
  fi
  write_compose
  if [[ "$self" != "$(pwd)/huddle" ]]; then cp "$self" ./huddle; chmod +x ./huddle; fi

  local port
  for port in 443 80; do
    if command -v lsof >/dev/null && lsof -nP -iTCP:"$port" -sTCP:LISTEN 2>/dev/null | awk 'NR>1 && $1 !~ /^com\.docke/' | grep -q .; then
      lsof -nP -iTCP:"$port" -sTCP:LISTEN >&2 || true
      die "Port $port is in use on this machine; Huddle needs it for https://$(domain)/."
    fi
  done

  if [[ "$offline" == 1 ]]; then
    step "Using images already on this machine"
    docker image inspect "$(env_get HUDDLE_RUNTIME_IMAGE)" "$(env_get HUDDLE_CADDY_IMAGE)" >/dev/null 2>&1 \
      || die "The images $(env_get HUDDLE_RUNTIME_IMAGE) and $(env_get HUDDLE_CADDY_IMAGE) are not on this machine."
  else
    step "Pulling images…"
    pull_images || die "Could not pull the images; nothing was started."
  fi
  step "Starting Huddle (the first start takes about a minute)…"
  docker compose up -d
  wait_healthy || die "Huddle did not become healthy in 3 minutes. See: ./huddle logs"
  [[ "$demo" == 1 ]] && seed_demo

  local creds; creds="$(credentials)"
  say ""
  say "✓ Huddle is running:  https://$(domain)/"
  say "  Super user:   $(printf '%s' "$creds" | json_field email)"
  say "  Password:     $(printf '%s' "$creds" | json_field password)"
  say "  Sign in at:   https://$(domain)/login"
  say "  Mailbox:      https://mail.$(domain)/   (same email and password)"
  say "  Licence:      $(license_line)"
  say ""
  say "  Next: cd $(pwd) && ./huddle trust-cert   (once, so the browser trusts Huddle)"
  say "  Then open https://$(domain)/login in Chrome, Edge or Firefox."
  say "  Manage Huddle with ./huddle (status, backup, logs, …)."
}

cmd_status() {
  need_install
  docker compose ps --format 'table {{.Service}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
  if https_get /api/health >/dev/null; then say "Health:  OK (https://$(domain)/)"; else say "Health:  not responding"; fi
  say "Licence: $(license_line)"
}

cmd_backup() {
  need_install
  if [[ "${1:-}" == "--list" ]]; then docker compose run --rm --no-deps -T runtime node runtime/backup.mjs list; return; fi
  local name cid
  if [[ -n "$(docker compose ps -q --status running runtime 2>/dev/null)" ]]; then
    name="$(docker compose exec -T runtime node runtime/backup.mjs create --reason manual | tail -1)"
  else
    name="$(docker compose run --rm --no-deps -T runtime node runtime/backup.mjs create --reason manual | tail -1)"
  fi
  [[ "$name" == huddle-backup-*.tar.gz ]] || die "Backup failed."
  mkdir -p backups
  cid="$(docker compose ps -aq runtime | head -1)"
  docker cp "${cid}:/backups/${name}" "backups/${name}"
  chmod 600 "backups/${name}"
  say "✓ Backup written: $(pwd)/backups/${name}"
  say "  It holds all company data and secrets: store it safely, with a copy of .env."
}

cmd_restore() {
  need_install
  local src="${1:-}" yes="${2:-}"
  [[ -n "$src" ]] || die "Usage: ./huddle restore <backup file> [--yes]   (./huddle backup --list shows backups in Huddle)"
  if [[ "$yes" != "--yes" ]]; then
    say "This replaces ALL current Huddle data with: $src"
    local answer; read -r -p "Type RESTORE to continue: " answer
    [[ "$answer" == "RESTORE" ]] || die "Cancelled."
  fi
  step "Taking a safety backup of the current data…"
  docker compose exec -T runtime node runtime/backup.mjs create --reason pre-restore >/dev/null 2>&1 \
    || docker compose run --rm --no-deps -T runtime node runtime/backup.mjs create --reason pre-restore >/dev/null
  step "Stopping Huddle…"
  docker compose stop runtime caddy >/dev/null
  trap 'step "Starting Huddle…"; docker compose up -d >/dev/null' EXIT
  local name; name="$(basename "$src")"
  if [[ -f "$src" ]]; then
    docker compose run --rm --no-deps -T runtime sh -c "cat > '/backups/${name}.part' && mv '/backups/${name}.part' '/backups/${name}'" < "$src"
  fi
  step "Restoring…"
  docker compose run --rm --no-deps -T runtime node runtime/backup.mjs restore "$name"
  say "✓ Restored. The data from just before is kept as a pre-restore backup (./huddle backup --list)."
}

cmd_cert() {
  need_install
  if [[ "${1:-}" == "--internal" ]]; then
    env_set HUDDLE_TLS internal
  else
    local cert="${1:-}" key="${2:-}"
    [[ -f "$cert" && -f "$key" ]] || die "Usage: ./huddle cert <fullchain.pem> <privkey.pem>   |   ./huddle cert --internal"
    grep -q "BEGIN CERTIFICATE" "$cert" || die "$cert is not a PEM certificate."
    grep -q "PRIVATE KEY" "$key" || die "$key is not a PEM private key."
    if command -v openssl >/dev/null; then
      local d; d="$(domain)"
      openssl x509 -in "$cert" -noout -ext subjectAltName 2>/dev/null | grep -qE "DNS:(\*\.)?${d//./\\.}" \
        || say "Warning: the certificate does not list $d or *.$d." >&2
    fi
    local f
    for f in "$cert:fullchain.pem" "$key:privkey.pem"; do
      docker compose run --rm --no-deps -T --entrypoint sh caddy -c \
        "mkdir -p /data/certs && umask 077 && cat > /data/certs/.${f##*:}.new && mv -f /data/certs/.${f##*:}.new /data/certs/${f##*:}" < "${f%%:*}"
    done
    env_set HUDDLE_TLS "/data/certs/fullchain.pem /data/certs/privkey.pem"
  fi
  docker compose up -d caddy >/dev/null
  say "✓ TLS: $(env_get HUDDLE_TLS)"
}

cmd_trust_cert() {
  need_install
  local crt="huddle-local-ca.crt"
  docker compose cp caddy:/data/caddy/pki/authorities/local/root.crt "$crt" >/dev/null \
    || die "Could not read the local certificate authority. Is Huddle running? (./huddle status)"
  step "Exported Huddle's local certificate authority to $(pwd)/$crt"
  case "$(uname -s)" in
    Darwin)
      sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain "$crt"
      say "✓ Trusted in the macOS System keychain. Restart your browser."
      say "  Firefox keeps its own list: Settings → Certificates → Import → $crt" ;;
    Linux)
      if [[ -d /usr/local/share/ca-certificates ]]; then
        sudo cp "$crt" /usr/local/share/ca-certificates/huddle-local-ca.crt && sudo update-ca-certificates
      elif [[ -d /etc/pki/ca-trust/source/anchors ]]; then
        sudo cp "$crt" /etc/pki/ca-trust/source/anchors/ && sudo update-ca-trust
      else
        say "Import $crt into your system or browser certificate store."; return
      fi
      say "✓ Trusted system-wide. Browsers may also need: Settings → Certificates → Import → $crt" ;;
    *) say "Import $(pwd)/$crt as a trusted root certificate in your system or browser." ;;
  esac
}

cmd_license() {
  need_install
  if [[ -n "${1:-}" ]]; then
    [[ "$1" == HUDDLE1.* ]] || die "That does not look like a Huddle licence (it starts with HUDDLE1.)."
    env_set HUDDLE_LICENSE "$1"
    docker compose up -d >/dev/null
    wait_healthy || true
    say "✓ Licence installed"
  fi
  say "Licence: $(license_line)"
  https_get /__huddle/license | sed 's/^/  /'; say ""
}

cmd_upgrade() {
  need_install
  local v="${1:-}"
  [[ -n "$v" ]] || die "Usage: ./huddle upgrade <version>   (for example 1.1.0)"
  step "Backing up first…"
  cmd_backup >/dev/null && step "Backup done"
  local rt cy; rt="$(env_get HUDDLE_RUNTIME_IMAGE)"; cy="$(env_get HUDDLE_CADDY_IMAGE)"
  env_set HUDDLE_RUNTIME_IMAGE "${rt%:*}:$v"
  env_set HUDDLE_CADDY_IMAGE "${cy%:*}:$v"
  pull_images || { env_set HUDDLE_RUNTIME_IMAGE "$rt"; env_set HUDDLE_CADDY_IMAGE "$cy"; die "Could not pull version $v; nothing was changed."; }
  docker compose up -d
  wait_healthy || die "Version $v did not become healthy. See ./huddle logs. To go back, restore the pre-upgrade backup with the previous version."
  say "✓ Upgraded to $v"
}

cmd_uninstall() {
  need_install
  if [[ "${1:-}" == "--delete-data" ]]; then
    say "This deletes Huddle and ALL its data and backups inside Docker. Copies in ./backups are kept."
    local answer; read -r -p "Type DELETE to continue: " answer
    [[ "$answer" == "DELETE" ]] || die "Cancelled."
    docker compose --profile embeddings down -v
    say "✓ Huddle and its data were removed. This folder still holds .env and ./backups."
  else
    docker compose --profile embeddings down
    say "✓ Huddle was stopped and its containers removed. The data is kept; ./huddle start brings it back."
  fi
}

# ── Dispatch ─────────────────────────────────────────────────────────────────

cmd="${1:-install}"
case "$cmd" in
  install) [[ $# -gt 0 ]] && shift; cmd_install "$@"; exit ;;
  --*) cmd_install "$@"; exit ;;
esac
# Every other command runs in the install folder: the folder of this script.
cd "$(dirname "$0")"
shift
case "$cmd" in
  status) cmd_status ;;
  credentials)
    need_install
    c="$(credentials)"
    [[ -n "$c" ]] || die "Could not read the sign-in details. Is Huddle running? (./huddle status)"
    say "Sign in at: https://$(domain)/login"
    say "Email:      $(printf '%s' "$c" | json_field email)"
    say "Password:   $(printf '%s' "$c" | json_field password)"
    say "(The password set at install. If you changed it in Huddle since, use the new one.)" ;;
  start) need_install; docker compose up -d; wait_healthy && say "✓ Huddle is running: https://$(domain)/" ;;
  stop) need_install; docker compose stop ;;
  restart) need_install; docker compose up -d --force-recreate; wait_healthy && say "✓ Huddle is running: https://$(domain)/" ;;
  logs) need_install; docker compose logs -f --tail 200 runtime ;;
  backup) cmd_backup "$@" ;;
  restore) cmd_restore "$@" ;;
  cert) cmd_cert "$@" ;;
  trust-cert) cmd_trust_cert ;;
  license) cmd_license "$@" ;;
  demo) need_install; seed_demo; say "✓ Sample company: https://demo.$(domain)/" ;;
  upgrade) cmd_upgrade "$@" ;;
  uninstall) cmd_uninstall "$@" ;;
  -h|--help|help) sed -n '3,26p' "$0" | sed -e 's/^# \{0,1\}//' -e '/^─/d' ;;
  *) die "Unknown command: $cmd   (./huddle help)" ;;
esac
