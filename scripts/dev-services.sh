#!/usr/bin/env bash
# Manage local PostgreSQL 18 + Redis for development.
#   bash scripts/dev-services.sh start|stop|status
#   Windows: the portable toolchain (.tools/), own cluster in .tools/pgdata, superuser postgres/postgres.
#   macOS:   Homebrew services (scripts/setup-mac.sh); Homebrew's cluster trusts the macOS user as superuser.
# Every start ensures the role, databases (dev + test) and extensions exist.
# Development-only credentials; the servers only listen on localhost.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=/dev/null
source "$ROOT/scripts/env.sh"

PGDATA="$ROOT/.tools/pgdata"
PGPORT="${PGPORT:-5432}"
REDIS_PORT="${REDIS_PORT:-6379}"
DB_USER="${DB_USERNAME:-medical_user}"
DB_PASS="${DB_PASSWORD:-medical_dev_password}"
LOGDIR="$ROOT/.tools/logs"

if [ "$(uname -s)" = "Darwin" ]; then
  PLATFORM=mac PG_SUPERUSER="$(whoami)" PG_SUPERPASS=""
else
  PLATFORM=win PG_SUPERUSER=postgres PG_SUPERPASS=postgres
fi

su_psql() { PGPASSWORD="$PG_SUPERPASS" psql -h localhost -p "$PGPORT" -U "$PG_SUPERUSER" "$@"; }

pg_bootstrap() {
  su_psql -d postgres -v ON_ERROR_STOP=1 -q <<SQL
DO \$\$ BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = '$DB_USER') THEN
    CREATE ROLE $DB_USER LOGIN PASSWORD '$DB_PASS' CREATEDB;
  END IF;
END \$\$;
SQL
  for db in medical_booking medical_booking_test; do
    if ! su_psql -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$db'" | grep -q 1; then
      su_psql -d postgres -q -c "CREATE DATABASE $db OWNER $DB_USER"
    fi
    # Extensions require superuser; create them once here so migrations can rely on them.
    su_psql -d "$db" -q -c "CREATE EXTENSION IF NOT EXISTS btree_gist; CREATE EXTENSION IF NOT EXISTS pg_trgm;"
  done
}

wait_until() { # seconds command... — retries the command once a second
  local tries=$1; shift
  for _ in $(seq 1 "$tries"); do "$@" >/dev/null 2>&1 && return 0; sleep 1; done
  return 1
}

# ---- Windows: portable binaries from .tools/ ----------------------------------------------

win_pg_init() {
  [ -f "$PGDATA/PG_VERSION" ] && return 0
  echo "-> initializing PostgreSQL cluster"
  local pw; pw="$(mktemp)"; echo "postgres" > "$pw"
  initdb -D "$PGDATA" -U postgres --pwfile="$pw" -E UTF8 --locale=C \
    --auth-local=scram-sha-256 --auth-host=scram-sha-256 >/dev/null
  rm -f "$pw"
  {
    echo "listen_addresses = 'localhost'"
    echo "port = $PGPORT"
    echo "timezone = 'Africa/Cairo'"
  } >> "$PGDATA/postgresql.conf"
}

win_start() {
  mkdir -p "$LOGDIR"
  win_pg_init
  if pg_ctl -D "$PGDATA" status >/dev/null 2>&1; then
    echo "postgres already running"
  else
    # Fully detach stdio so the daemon doesn't hold the caller's pipe open.
    pg_ctl -D "$PGDATA" -l "$LOGDIR/postgres.log" -w start </dev/null >/dev/null 2>&1
    echo "postgres started on :$PGPORT"
  fi
  pg_bootstrap

  if redis-cli -p "$REDIS_PORT" ping >/dev/null 2>&1; then
    echo "redis already running"
  else
    mkdir -p "$ROOT/.tools/redis-data"
    powershell.exe -NoProfile -Command "Start-Process -WindowStyle Hidden -FilePath '$(cygpath -w "$ROOT/.tools/redis/redis-server.exe")' -ArgumentList '--port $REDIS_PORT --bind 127.0.0.1 --dir \"$(cygpath -w "$ROOT/.tools/redis-data")\" --logfile \"$(cygpath -w "$LOGDIR/redis.log")\"'"
    wait_until 10 redis-cli -p "$REDIS_PORT" ping
    redis-cli -p "$REDIS_PORT" ping >/dev/null && echo "redis started on :$REDIS_PORT"
  fi
}

win_stop() {
  pg_ctl -D "$PGDATA" -m fast stop >/dev/null 2>&1 && echo "postgres stopped" || echo "postgres not running"
  redis-cli -p "$REDIS_PORT" shutdown nosave >/dev/null 2>&1 && echo "redis stopped" || echo "redis not running"
}

# ---- macOS: Homebrew services ('run' starts them now without registering them at login) ---

mac_start() {
  if pg_isready -h localhost -p "$PGPORT" -q; then
    echo "postgres already running"
  else
    brew services run postgresql@18 >/dev/null
    wait_until 30 pg_isready -h localhost -p "$PGPORT" -q \
      || { echo "postgres did not start: see 'brew services info postgresql@18'"; exit 1; }
    echo "postgres started on :$PGPORT"
  fi
  pg_bootstrap

  if redis-cli -p "$REDIS_PORT" ping >/dev/null 2>&1; then
    echo "redis already running"
  else
    brew services run redis >/dev/null
    wait_until 15 redis-cli -p "$REDIS_PORT" ping || { echo "redis did not start: see 'brew services info redis'"; exit 1; }
    echo "redis started on :$REDIS_PORT"
  fi
}

mac_stop() {
  brew services stop postgresql@18 >/dev/null 2>&1 && echo "postgres stopped" || echo "postgres not running"
  brew services stop redis >/dev/null 2>&1 && echo "redis stopped" || echo "redis not running"
}

status() {
  pg_isready -h localhost -p "$PGPORT" -q && echo "postgres: running" || echo "postgres: stopped"
  redis-cli -p "$REDIS_PORT" ping >/dev/null 2>&1 && echo "redis: running" || echo "redis: stopped"
}

case "${1:-}" in
  start) "${PLATFORM}_start" ;;
  stop) "${PLATFORM}_stop" ;;
  status) status ;;
  *) echo "usage: $0 start|stop|status"; exit 1 ;;
esac
