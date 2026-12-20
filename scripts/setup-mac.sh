#!/usr/bin/env bash
# macOS setup, idempotent: installs ONLY the tools that are missing, with Homebrew.
#   PHP >= 8.3 with pdo_pgsql (installs php@8.4), Composer, PostgreSQL 18, Redis, Node.js >= 20.9
# Services, databases, .env, composer/npm install, migrations and demo data are handled by scripts/dev.sh.
# Usage: bash scripts/setup-mac.sh   (dev.command runs it before every start; it is quick once everything is there)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ "$(uname -s)" = "Darwin" ] || { echo "macOS only. On Windows use scripts/setup-toolchain.sh."; exit 1; }

# --- Homebrew (may be installed but missing from PATH in a double-clicked shell) ---------------
load_brew() {
  command -v brew >/dev/null 2>&1 && return 0
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$b" ]; then eval "$("$b" shellenv)"; return 0; fi
  done
  return 1
}
if ! load_brew; then
  echo "-> installing Homebrew (it asks for your Mac password once)"
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  load_brew
fi

installed() { brew list --versions "$1" >/dev/null 2>&1; }
ensure() { # formula — brew install unless already installed
  if installed "$1"; then echo "✓ $1"; else echo "-> installing $1"; brew install "$1"; fi
}

# shellcheck source=/dev/null
source "$ROOT/scripts/env.sh" # puts an installed php@8.4 / postgresql@18 first on PATH

# --- PHP: any PHP >= 8.3 with pdo_pgsql already on PATH is fine ---------------------------------
if command -v php >/dev/null 2>&1 && php -r 'exit(PHP_VERSION_ID >= 80300 && extension_loaded("pdo_pgsql") ? 0 : 1);'; then
  echo "✓ php $(php -r 'echo PHP_VERSION;')"
else
  ensure php@8.4
fi

if command -v composer >/dev/null 2>&1; then echo "✓ composer"; else ensure composer; fi

# --- PostgreSQL: reuse a server already running on :5432 (e.g. Postgres.app), else postgresql@18 ---
if installed postgresql@18; then
  echo "✓ postgresql@18"
elif command -v pg_isready >/dev/null 2>&1 && pg_isready -h localhost -p 5432 -q; then
  echo "✓ using the PostgreSQL server already running on :5432"
else
  ensure postgresql@18
fi

if installed redis || redis-cli ping >/dev/null 2>&1; then echo "✓ redis"; else ensure redis; fi

if command -v node >/dev/null 2>&1 && node -e 'const [a, b] = process.versions.node.split(".").map(Number); process.exit(a > 20 || (a === 20 && b >= 9) ? 0 : 1)'; then
  echo "✓ node $(node -v)"
else
  ensure node
fi

# --- A frontend copied from Windows holds Windows-only native binaries: reinstall it here ---------
if [ -d "$ROOT/frontend/node_modules" ] && ! ls -d "$ROOT"/frontend/node_modules/@next/swc-darwin-* >/dev/null 2>&1; then
  echo "-> frontend/node_modules was installed on another OS: removing it (dev.sh reinstalls it)"
  rm -rf "$ROOT/frontend/node_modules" "$ROOT/frontend/.next"
fi

echo "✓ macOS toolchain ready"
