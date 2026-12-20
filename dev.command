#!/bin/bash
# macOS: double-click to run the whole project (the dev.bat of macOS). Ctrl+C stops everything.
# The first run installs whatever is missing (Homebrew, PHP, Composer, PostgreSQL, Redis, Node) and prepares the app.
cd "$(dirname "$0")" || exit 1
bash scripts/setup-mac.sh && bash scripts/dev.sh
