#!/usr/bin/env bash
set -euo pipefail
umask 077

key=$(secret-tool lookup openrouter api_key)

printf 'OPENROUTER_API_KEY=%s\nANTHROPIC_AUTH_TOKEN=%s\n' \
  "$key" "$key" > .devcontainer/.env