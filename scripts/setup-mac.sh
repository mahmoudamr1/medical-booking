#!/usr/bin/env bash
# macOS setup, idempotent. Installs the whole toolchain INSIDE the project (.tools/, gitignored):
# nothing system-wide and no Homebrew, so deleting the project folder removes everything.
#   micromamba (one binary) + prebuilt conda-forge packages, one small environment per tool
#   (their newest builds pin different library versions, so they cannot share one environment):
#     PHP 8.5 (pdo_pgsql, intl, mbstring, ...), PostgreSQL 18, Redis 8, Node.js 24 — plus Composer.
# Services, databases, .env, composer/npm install, migrations and demo data are handled by scripts/dev.sh.
# Usage: bash scripts/setup-mac.sh   (dev.command runs it before every start; it is instant once installed)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLS="$ROOT/.tools"
[ "$(uname -s)" = "Darwin" ] || { echo "macOS only. On Windows use scripts/setup-toolchain.sh."; exit 1; }
# shellcheck source=/dev/null
source "$ROOT/scripts/env.sh" # MAMBA_ROOT_PREFIX, PHPRC and caches inside .tools/

# --- micromamba ------------------------------------------------------------------------------
MM="$TOOLS/bin/micromamba"
if [ ! -x "$MM" ]; then
  echo "-> downloading micromamba"
  arch=osx-64
  if [ "$(uname -m)" = "arm64" ]; then arch=osx-arm64; fi
  mkdir -p "$TOOLS"
  curl -fsSL "https://micro.mamba.pm/api/micromamba/$arch/latest" | tar -xj -C "$TOOLS" bin/micromamba
fi

tool_env() { # name binary spec — one conda-forge environment per tool: .tools/envs/<name>
  local name=$1 binary=$2 spec=$3 prefix="$TOOLS/envs/$1"
  if [ -x "$prefix/bin/$binary" ]; then echo "✓ $name"; return 0; fi
  echo "-> installing $spec"
  rm -rf "$prefix" # a half-finished earlier attempt
  "$MM" create --yes --quiet --no-rc --override-channels -c conda-forge -p "$prefix" "$spec"
}
tool_env php php php=8.5
tool_env pgsql pg_ctl postgresql=18
tool_env redis redis-server redis-server=8
tool_env node node nodejs=24

# --- Composer and php.ini --------------------------------------------------------------------
if [ ! -s "$TOOLS/composer/composer.phar" ]; then
  echo "-> downloading composer"
  mkdir -p "$TOOLS/composer"
  curl -fsSL -o "$TOOLS/composer/composer.phar" https://getcomposer.org/download/latest-stable/composer.phar
fi
mkdir -p "$TOOLS/etc"
[ -f "$TOOLS/etc/php.ini" ] || cat > "$TOOLS/etc/php.ini" <<'INI'
memory_limit=1G
date.timezone=Africa/Cairo
upload_max_filesize=10M
post_max_size=12M
opcache.enable=1
opcache.enable_cli=1
INI

# --- Check what the app needs --------------------------------------------------------------------
# shellcheck source=/dev/null
source "$ROOT/scripts/env.sh" # put the new environments on PATH
php -r 'foreach (["pdo_pgsql", "intl", "mbstring", "openssl", "sodium", "zip", "bcmath", "pcntl"] as $e) { if (!extension_loaded($e)) { fwrite(STDERR, "PHP is missing the $e extension\n"); exit(1); } }'
for bin in psql initdb pg_ctl pg_isready redis-server redis-cli node npm; do
  command -v "$bin" >/dev/null || { echo "missing $bin in .tools/envs"; exit 1; }
done

# --- A frontend copied from Windows holds Windows-only native binaries: reinstall it here ---------
# Also when node_modules/.bin is missing (a zip or download drops its symlinks: "next: command not found").
if [ -d "$ROOT/frontend/node_modules" ] && { ! ls -d "$ROOT"/frontend/node_modules/@next/swc-darwin-* >/dev/null 2>&1 \
    || [ ! -e "$ROOT/frontend/node_modules/.bin/next" ]; }; then
  echo "-> frontend/node_modules was copied from elsewhere: removing it (dev.sh reinstalls it)"
  rm -rf "$ROOT/frontend/node_modules" "$ROOT/frontend/.next"
fi

echo "✓ toolchain ready in .tools/ (PHP $(php -r 'echo PHP_VERSION;'), Node $(node -v))"
