#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

# 1. Remove the secrets file written by initializeCommand
rm -f .devcontainer/.env

# 2. Apply the firewall
sudo /usr/local/bin/init-firewall.sh

# 3. Test call to OpenRouter (non-fatal)
: "${ANTHROPIC_BASE_URL:?not set}"
: "${OPENROUTER_API_KEY:?not set}"
: "${ANTHROPIC_MODEL:?not set}"

echo "Testing ${ANTHROPIC_MODEL} via ${ANTHROPIC_BASE_URL} ..."

payload=$(cat <<EOF
{
  "model": "${ANTHROPIC_MODEL}",
  "max_tokens": 200,
  "messages": [
    {"role": "user", "content": "Introduce yourself in two sentences."}
  ]
}
EOF
)

if response=$(curl -sS --fail-with-body --max-time 60 \
    "${ANTHROPIC_BASE_URL%/}/v1/messages" \
    -H "Authorization: Bearer ${OPENROUTER_API_KEY}" \
    -H "content-type: application/json" \
    -d "$payload"); then
  echo "$response" \
    | grep -o '"text": *"\(\\.\|[^"\\]\)*"' \
    | sed -e 's/^"text": *"//' -e 's/"$//' \
          -e 's/\\n/\n/g' -e 's/\\"/"/g' \
    || echo "$response"
else
  echo "WARNING: OpenRouter test call failed:" >&2
  echo "$response" >&2
fi