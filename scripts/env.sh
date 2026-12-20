#!/usr/bin/env bash
# Source this file to use the project-local toolchain:  source scripts/env.sh
# Everything lives in .tools/ (gitignored), so deleting the project folder removes it all.
#   Windows: portable binaries from scripts/setup-toolchain.sh
#   macOS:   conda-forge environments from scripts/setup-mac.sh (one per tool, in .tools/envs/)
_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
_TOOLS="$_ROOT/.tools"

# Package caches stay inside the project too.
export npm_config_cache="$_TOOLS/cache/npm"
export COMPOSER_HOME="$_TOOLS/cache/composer"
export COMPOSER_CACHE_DIR="$_TOOLS/cache/composer/cache"
export NEXT_TELEMETRY_DISABLED=1

if [ "$(uname -s)" = "Darwin" ]; then
  export MAMBA_ROOT_PREFIX="$_TOOLS/mamba" MAMBA_REGISTER_ENVS=false
  export PHPRC="$_TOOLS/etc" # .tools/etc/php.ini
  for _env in node redis pgsql php; do # prepended in turn, so php ends up first
    if [ -d "$_TOOLS/envs/$_env/bin" ]; then export PATH="$_TOOLS/envs/$_env/bin:$PATH"; fi
  done
else
  export PATH="$_TOOLS/php:$_TOOLS/composer:$_TOOLS/pgsql/bin:$_TOOLS/redis:$PATH"
fi

composer() { php "$_TOOLS/composer/composer.phar" "$@"; }
