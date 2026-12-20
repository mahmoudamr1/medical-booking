#!/bin/bash
# macOS: double-click to run the whole project (the dev.bat of macOS). Ctrl+C stops everything.
# The first run downloads PHP, Composer, PostgreSQL, Redis and Node into .tools/ (inside the project, nothing
# system-wide) and prepares the app.
cd "$(dirname "$0")" || exit 1
bash scripts/setup-mac.sh && bash scripts/dev.sh
