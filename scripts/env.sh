#!/usr/bin/env bash
# Source this file to put the project's toolchain on PATH:  source scripts/env.sh
#   Windows: the portable toolchain in .tools/ (scripts/setup-toolchain.sh)
#   macOS:   Homebrew's keg-only php@8.4 / postgresql@18 when installed (scripts/setup-mac.sh)
_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [ "$(uname -s)" = "Darwin" ]; then
  _BREW="$(brew --prefix 2>/dev/null || true)"
  for _formula in postgresql@18 php@8.4; do
    if [ -n "$_BREW" ] && [ -d "$_BREW/opt/$_formula/bin" ]; then
      export PATH="$_BREW/opt/$_formula/bin:$PATH"
    fi
  done
else
  export PATH="$_ROOT/.tools/php:$_ROOT/.tools/composer:$_ROOT/.tools/pgsql/bin:$_ROOT/.tools/redis:$PATH"
  composer() { php "$_ROOT/.tools/composer/composer.phar" "$@"; }
fi
