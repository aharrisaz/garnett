#!/usr/bin/env bash
set -euo pipefail
curl -sS --fail -X POST -H 'Content-Type: application/json' \
  -d "{\"text\": \"$1\"}" "${SLACK_WEBHOOK_URL}"
