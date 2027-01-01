#!/usr/bin/env bash
set -euo pipefail
umask 077

cd "$(dirname "$0")/.."

if ! command -v secret-tool >/dev/null 2>&1; then
  echo "ERROR: secret-tool is not installed on the host (Debian/Ubuntu package: libsecret-tools)" >&2
  exit 1
fi

key=$(secret-tool lookup openrouter api_key) || {
  echo "ERROR: could not read the key from the keyring (locked?)" >&2
  exit 1
}
if [ -z "$key" ]; then
  echo "ERROR: the keyring has no secret with openrouter = api_key" >&2
  exit 1
fi

if [[ ! "$key" =~ ^[A-Za-z0-9._~-]+$ ]]; then
  echo "ERROR: the stored key contains unexpected characters" >&2
  exit 1
fi

tmp=$(mktemp .devcontainer/.env.XXXXXX)
trap 'rm -f "$tmp"' EXIT
printf 'OPENROUTER_API_KEY=%s\nANTHROPIC_AUTH_TOKEN=%s\n' "$key" "$key" > "$tmp"
mv -f "$tmp" .devcontainer/.env