#!/bin/bash
# Wait at most five minutes; never contact a credential-bearing Telegram URL.
set -euo pipefail
for ((attempt=1; attempt<=20; attempt++)); do
  if curl --silent --show-error --fail --output /dev/null \
    --connect-timeout 5 --max-time 10 https://api.telegram.org 2>/dev/null; then
    exit 0
  fi
  sleep 5
done
echo 'Telegram DNS/HTTPS readiness timed out after bounded retries.' >&2
exit 1
