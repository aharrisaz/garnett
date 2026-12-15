#!/bin/sh
# Post a deploy notice to the release tracker.
set -e
curl -sS -X POST "https://tracker.example.com/api/deploys" \
  -H "Authorization: Bearer ${TRACKER_API_KEY}" \
  -H "Content-Type: application/json" \
  -d "{\"service\":\"payments-api\",\"env\":\"${APP_ENV}\",\"sha\":\"${CI_COMMIT_SHORT_SHA}\"}"
